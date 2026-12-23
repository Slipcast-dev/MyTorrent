use librqbit::api::{Api, ApiTorrentListOpts, TorrentIdOrHash};
use librqbit::limits::LimitsConfig;
use librqbit::{AddTorrent, AddTorrentOptions, Session, SessionOptions, SessionPersistenceConfig};
use once_cell::sync::OnceCell;
use serde::Serialize;
use std::collections::HashSet;
use std::ffi::{CStr, CString};
use std::num::NonZeroU32;
use std::os::raw::c_char;
use std::path::PathBuf;
use std::sync::{Arc, RwLock};
use tokio::runtime::Runtime;

struct EngineState {
    session: Arc<Session>,
    api: Api,
}

static RUNTIME: OnceCell<Runtime> = OnceCell::new();
static ENGINE: OnceCell<RwLock<Option<EngineState>>> = OnceCell::new();

fn rt() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .expect("Failed to create tokio runtime")
    })
}

fn engine_lock() -> &'static RwLock<Option<EngineState>> {
    ENGINE.get_or_init(|| RwLock::new(None))
}

#[derive(Serialize)]
struct FfiResult<T: Serialize> {
    ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    data: Option<T>,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<String>,
}

fn to_c_json<T: Serialize>(res: FfiResult<T>) -> *mut c_char {
    let json = serde_json::to_string(&res).unwrap_or_else(|_| {
        "{\"ok\":false,\"error\":\"serialization failure\"}".to_string()
    });
    CString::new(json)
        .unwrap_or_else(|_| CString::new("{\"ok\":false,\"error\":\"nul byte\"}").unwrap())
        .into_raw()
}

fn ok_json<T: Serialize>(data: T) -> *mut c_char {
    to_c_json(FfiResult {
        ok: true,
        data: Some(data),
        error: None,
    })
}

fn err_json(msg: impl Into<String>) -> *mut c_char {
    to_c_json(FfiResult::<()>::from_err(msg.into()))
}

impl FfiResult<()> {
    fn from_err(msg: String) -> Self {
        Self {
            ok: false,
            data: None,
            error: Some(msg),
        }
    }
}

unsafe fn cstr_to_string(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok().map(|s| s.to_string())
}

fn with_engine<F, R>(f: F) -> Result<R, String>
where
    F: FnOnce(&EngineState) -> Result<R, String>,
{
    let guard = engine_lock()
        .read()
        .map_err(|_| "Engine lock poisoned".to_string())?;
    let state = guard
        .as_ref()
        .ok_or_else(|| "Engine not initialized".to_string())?;
    f(state)
}

#[no_mangle]
pub extern "C" fn mt_free_string(ptr: *mut c_char) {
    if ptr.is_null() {
        return;
    }
    unsafe {
        let _ = CString::from_raw(ptr);
    }
}

#[no_mangle]
pub extern "C" fn mt_init(
    default_dir: *const c_char,
    persistence_dir: *const c_char,
    down_bps: u32,
    up_bps: u32,
) -> *mut c_char {
    let default_path = match unsafe { cstr_to_string(default_dir) } {
        Some(s) if !s.is_empty() => PathBuf::from(s),
        _ => return err_json("Invalid default_dir"),
    };
    let persist_path = unsafe { cstr_to_string(persistence_dir) }
        .filter(|s| !s.is_empty())
        .map(PathBuf::from);

    let _ = std::fs::create_dir_all(&default_path);
    if let Some(ref p) = persist_path {
        let _ = std::fs::create_dir_all(p);
    }

    let opts = SessionOptions {
        fastresume: true,
        persistence: persist_path.map(|folder| SessionPersistenceConfig::Json {
            folder: Some(folder),
        }),
        ratelimits: LimitsConfig {
            download_bps: NonZeroU32::new(down_bps),
            upload_bps: NonZeroU32::new(up_bps),
        },
        disable_local_service_discovery: false,
        ..Default::default()
    };

    let result = rt().block_on(async move { Session::new_with_opts(default_path, opts).await });

    match result {
        Ok(session) => {
            let api = Api::new(session.clone(), None);
            if let Ok(mut guard) = engine_lock().write() {
                *guard = Some(EngineState { session, api });
            }
            ok_json(true)
        }
        Err(e) => err_json(format!("Session init failed: {e}")),
    }
}

#[no_mangle]
pub extern "C" fn mt_add_magnet(
    magnet: *const c_char,
    output_dir: *const c_char,
    paused: bool,
) -> *mut c_char {
    let magnet_str = match unsafe { cstr_to_string(magnet) } {
        Some(s) if !s.is_empty() => s,
        _ => return err_json("Empty magnet link"),
    };
    let out_dir = unsafe { cstr_to_string(output_dir) }.filter(|s| !s.is_empty());

    let res = with_engine(|state| {
        let api = state.api.clone();
        let opts = AddTorrentOptions {
            paused,
            overwrite: true,
            output_folder: out_dir,
            ..Default::default()
        };
        rt().block_on(async move {
            api.api_add_torrent(AddTorrent::from_url(magnet_str), Some(opts))
                .await
                .map_err(|e| e.to_string())
        })
    });

    match res {
        Ok(resp) => ok_json(resp),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_add_torrent_file(
    path: *const c_char,
    output_dir: *const c_char,
    paused: bool,
) -> *mut c_char {
    let file_path = match unsafe { cstr_to_string(path) } {
        Some(s) if !s.is_empty() => s,
        _ => return err_json("Empty file path"),
    };
    let bytes = match std::fs::read(&file_path) {
        Ok(b) => b,
        Err(e) => return err_json(format!("Failed to read torrent file: {e}")),
    };
    let out_dir = unsafe { cstr_to_string(output_dir) }.filter(|s| !s.is_empty());

    let res = with_engine(|state| {
        let api = state.api.clone();
        let opts = AddTorrentOptions {
            paused,
            overwrite: true,
            output_folder: out_dir,
            ..Default::default()
        };
        rt().block_on(async move {
            api.api_add_torrent(AddTorrent::from_bytes(bytes), Some(opts))
                .await
                .map_err(|e| e.to_string())
        })
    });

    match res {
        Ok(resp) => ok_json(resp),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_list_torrents() -> *mut c_char {
    let res = with_engine(|state| {
        let list = state
            .api
            .api_torrent_list_ext(ApiTorrentListOpts { with_stats: true });
        Ok(list)
    });

    match res {
        Ok(list) => ok_json(list),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_pause(id: usize) -> *mut c_char {
    let res = with_engine(|state| {
        let api = state.api.clone();
        rt().block_on(async move {
            api.api_torrent_action_pause(TorrentIdOrHash::Id(id))
                .await
                .map(|_| true)
                .map_err(|e| e.to_string())
        })
    });
    match res {
        Ok(v) => ok_json(v),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_resume(id: usize) -> *mut c_char {
    let res = with_engine(|state| {
        let api = state.api.clone();
        rt().block_on(async move {
            api.api_torrent_action_start(TorrentIdOrHash::Id(id))
                .await
                .map(|_| true)
                .map_err(|e| e.to_string())
        })
    });
    match res {
        Ok(v) => ok_json(v),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_delete(id: usize, delete_files: bool) -> *mut c_char {
    let res = with_engine(|state| {
        let api = state.api.clone();
        rt().block_on(async move {
            let fut = if delete_files {
                api.api_torrent_action_delete(TorrentIdOrHash::Id(id)).await
            } else {
                api.api_torrent_action_forget(TorrentIdOrHash::Id(id)).await
            };
            fut.map(|_| true).map_err(|e| e.to_string())
        })
    });
    match res {
        Ok(v) => ok_json(v),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_set_only_files(id: usize, indices_json: *const c_char) -> *mut c_char {
    let raw = match unsafe { cstr_to_string(indices_json) } {
        Some(s) => s,
        None => return err_json("Invalid indices_json"),
    };
    let indices: HashSet<usize> = match serde_json::from_str(&raw) {
        Ok(v) => v,
        Err(e) => return err_json(format!("JSON parse error: {e}")),
    };

    let res = with_engine(|state| {
        let api = state.api.clone();
        rt().block_on(async move {
            api.api_torrent_action_update_only_files(TorrentIdOrHash::Id(id), &indices)
                .await
                .map(|_| true)
                .map_err(|e| e.to_string())
        })
    });
    match res {
        Ok(v) => ok_json(v),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_set_rate_limits(down_bps: u32, up_bps: u32) -> *mut c_char {
    let res = with_engine(|state| {
        state
            .session
            .ratelimits
            .set_download_bps(NonZeroU32::new(down_bps));
        state
            .session
            .ratelimits
            .set_upload_bps(NonZeroU32::new(up_bps));
        Ok(true)
    });
    match res {
        Ok(v) => ok_json(v),
        Err(e) => err_json(e),
    }
}
