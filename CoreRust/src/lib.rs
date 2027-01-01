use librqbit::api::{Api, ApiTorrentListOpts, TorrentIdOrHash};
use librqbit::limits::LimitsConfig;
use librqbit::{AddTorrent, AddTorrentOptions, Session, SessionOptions, SessionPersistenceConfig};
use once_cell::sync::OnceCell;
use serde::Serialize;
use std::collections::HashSet;
use std::ffi::{CStr, CString};
use std::io::Read;
use std::num::NonZeroU32;
use std::os::raw::c_char;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::runtime::Runtime;
use tokio_util::sync::CancellationToken;

#[derive(Clone)]
struct EngineState {
    session: Arc<Session>,
    api: Api,
    mutations: Arc<tokio::sync::Mutex<()>>,
    online: bool,
}

#[derive(Default)]
struct EngineControl {
    generation: u64,
    cancellation: Option<CancellationToken>,
    state: Option<EngineState>,
}

static RUNTIME: OnceCell<Runtime> = OnceCell::new();
static ENGINE: Mutex<EngineControl> = Mutex::new(EngineControl {
    generation: 0,
    cancellation: None,
    state: None,
});

const MAX_TORRENT_BYTES: u64 = 8 * 1024 * 1024;
const MAGNET_TIMEOUT: Duration = Duration::from_secs(30);

fn rt() -> Result<&'static Runtime, String> {
    RUNTIME.get_or_try_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .map_err(|e| format!("Failed to create Tokio runtime: {e}"))
    })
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
    let json = serde_json::to_string(&res)
        .unwrap_or_else(|_| "{\"ok\":false,\"error\":\"serialization failure\"}".to_string());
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
    with_engine_for(None, f)
}

fn with_engine_for<F, R>(generation: Option<u64>, f: F) -> Result<R, String>
where
    F: FnOnce(&EngineState) -> Result<R, String>,
{
    // Не держим блокировку во время вызова librqbit. Это позволяет отменить
    // сетевой запрос сразу при смене интерфейса, даже если он ожидает пиров.
    let state = {
        let engine = ENGINE.lock().map_err(|_| "Engine lock poisoned")?;
        if generation.is_some_and(|value| value != engine.generation) {
            return Err("Network policy changed".into());
        }
        engine.state.clone().ok_or("Engine not initialized")?
    };
    if state.session.cancellation_token().is_cancelled() {
        return Err("Network policy changed".into());
    }
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| f(&state)))
        .map_err(|_| "Torrent engine rejected malformed input".to_string())?
}

#[no_mangle]
pub extern "C" fn mt_invalidate(generation: u64) {
    if let Ok(mut engine) = ENGINE.lock() {
        if generation > engine.generation {
            engine.generation = generation;
            if let Some(token) = &engine.cancellation {
                token.cancel();
            }
        }
    }
}

/// # Safety
/// Ненулевой указатель должен быть результатом вызова mt_* и освобождаться один раз.
#[no_mangle]
pub unsafe extern "C" fn mt_free_string(ptr: *mut c_char) {
    if ptr.is_null() {
        return;
    }
    unsafe {
        let _ = CString::from_raw(ptr);
    }
}

async fn pause_restored_torrents(session: &Session) {
    // Пауза через API одновременно сохраняет состояние librqbit. Никакие
    // настройки ручной паузы пользователя при смене интерфейса не меняются.
    let handles = session.with_torrents(|torrents| {
        torrents
            .filter(|(_, handle)| !handle.is_paused())
            .map(|(_, handle)| handle.clone())
            .collect::<Vec<_>>()
    });
    for handle in handles {
        let _ = session.pause(&handle).await;
    }
}

/// # Safety
/// Каждый ненулевой указатель должен ссылаться на действительную C-строку до возврата.
#[no_mangle]
pub unsafe extern "C" fn mt_init(
    default_dir: *const c_char,
    persistence_dir: *const c_char,
    interface: *const c_char,
    generation: u64,
    down_bps: u32,
    up_bps: u32,
    upload_disabled: bool,
) -> *mut c_char {
    let result =
        std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| -> Result<bool, String> {
            let default_path = unsafe { cstr_to_string(default_dir) }
                .filter(|s| !s.is_empty())
                .map(PathBuf::from)
                .ok_or("Invalid default_dir")?;
            let persist_path = unsafe { cstr_to_string(persistence_dir) }
                .filter(|s| !s.is_empty())
                .map(PathBuf::from)
                .ok_or("Invalid persistence_dir")?;
            let interface = unsafe { cstr_to_string(interface) }.ok_or("Invalid interface")?;
            let runtime = rt()?;
            let token = CancellationToken::new();
            let old = {
                let mut engine = ENGINE.lock().map_err(|_| "Engine lock poisoned")?;
                if generation != engine.generation {
                    return Err("Network policy changed".into());
                }
                engine.cancellation = Some(token.clone());
                engine.state.take()
            };
            if let Some(old) = old {
                runtime.block_on(async {
                    let _mutation = old.mutations.lock().await;
                    pause_restored_torrents(&old.session).await;
                    old.session.stop().await;
                });
            }

            std::fs::create_dir_all(&default_path).map_err(|e| e.to_string())?;
            std::fs::create_dir_all(&persist_path).map_err(|e| e.to_string())?;
            let has_saved_torrents = persist_path.join("session.json").is_file();
            let options = |device: &str, session_token: CancellationToken| {
                let offline = device.is_empty();
                let mut opts = SessionOptions {
                    fastresume: true,
                    persistence: Some(SessionPersistenceConfig::Json {
                        folder: Some(persist_path.clone()),
                    }),
                    cancellation_token: Some(session_token),
                    bind_device_name: (!offline).then(|| device.to_owned()),
                    ratelimits: LimitsConfig {
                        download_bps: NonZeroU32::new(down_bps),
                        upload_bps: NonZeroU32::new(up_bps),
                    },
                    disable_local_service_discovery: offline,
                    disable_trackers: offline,
                    disable_upload: upload_disabled,
                    ..Default::default()
                };
                if offline {
                    opts.dht = None;
                    // librqbit требует создать коннектор. В офлайн-сессии
                    // нет ни источника пиров, ни входящего слушателя.
                }
                opts
            };
            let session = runtime.block_on(async {
                let start = async {
                    if has_saved_torrents && !interface.is_empty() {
                        // При восстановлении после аварийного завершения librqbit
                        // может считать задачи запущенными. Сначала открываем их
                        // без сети, чтобы запуск дальше определил планировщик.
                        let offline = Session::new_with_opts(
                            default_path.clone(),
                            options("", token.child_token()),
                        )
                        .await?;
                        pause_restored_torrents(&offline).await;
                        offline.stop().await;
                    }
                    let result = Session::new_with_opts(
                        default_path,
                        options(&interface, token.child_token()),
                    )
                    .await;
                    if interface.is_empty() {
                        if let Ok(session) = &result {
                            pause_restored_torrents(session).await;
                        }
                    }
                    result
                };
                tokio::select! {
                    biased;
                    _ = token.cancelled() => Err("Network policy changed".into()),
                    result = start => result.map_err(|e| format!("Session init failed: {e:#}")),
                }
            })?;
            let api = Api::new(session.clone(), None);
            let mut engine = ENGINE.lock().map_err(|_| "Engine lock poisoned")?;
            if generation != engine.generation || token.is_cancelled() {
                return Err("Network policy changed".into());
            }
            engine.state = Some(EngineState {
                session,
                api,
                mutations: Arc::new(tokio::sync::Mutex::new(())),
                online: !interface.is_empty(),
            });
            Ok(true)
        }))
        .unwrap_or_else(|_| Err("Torrent engine initialization failed".into()));
    match result {
        Ok(value) => ok_json(value),
        Err(error) => err_json(error),
    }
}

fn add_new_torrent(
    state: &EngineState,
    input: AddTorrent<'static>,
    output: PathBuf,
    only_files: Option<Vec<usize>>,
) -> Result<librqbit::api::ApiAddTorrentResponse, String> {
    let runtime = rt()?;
    runtime.block_on(async {
        let _mutation = state.mutations.lock().await;
        if state.session.cancellation_token().is_cancelled() {
            return Err("Network policy changed".into());
        }
        // Новый импорт получает собственный каталог. Существующий путь не
        // используется повторно для записи новой задачи.
        std::fs::create_dir(&output)
            .map_err(|e| format!("Failed to create torrent directory: {e}"))?;
        let response = state
            .api
            .api_add_torrent(
                input,
                Some(AddTorrentOptions {
                    paused: true,
                    output_folder: Some(output.to_string_lossy().into_owned()),
                    only_files,
                    ..Default::default()
                }),
            )
            .await
            .map_err(|e| e.to_string());
        match response {
            Ok(item) if item.output_folder == output.to_string_lossy() => Ok(item),
            other => {
                let _ = std::fs::remove_dir(&output);
                Err(other
                    .err()
                    .unwrap_or_else(|| "Torrent is already in the list".into()))
            }
        }
    })
}

/// # Safety
/// Ненулевые указатели на ссылку и каталог должны ссылаться на C-строки до возврата.
#[no_mangle]
pub unsafe extern "C" fn mt_add_magnet(
    magnet: *const c_char,
    output_dir: *const c_char,
    generation: u64,
) -> *mut c_char {
    let result = with_engine_for(Some(generation), |state| {
        if !state.online {
            return Err("No network interface permitted".into());
        }
        let magnet = unsafe { cstr_to_string(magnet) }
            .filter(|m| m.starts_with("magnet:?") && m.len() <= 16 * 1024)
            .ok_or("Invalid magnet link")?;
        librqbit_core::magnet::Magnet::parse(&magnet)
            .map_err(|e| format!("Invalid magnet link: {e}"))?;
        let output = unsafe { cstr_to_string(output_dir) }
            .filter(|s| !s.is_empty())
            .map(PathBuf::from)
            .ok_or("Invalid output directory")?;
        let runtime = rt()?;
        // Сетевая стадия не создаёт файлов и может быть безопасно отменена.
        let resolved = runtime.block_on(async {
            let token = state.session.cancellation_token();
            tokio::select! {
                biased;
                _ = token.cancelled() => Err("Network policy changed".to_string()),
                result = tokio::time::timeout(MAGNET_TIMEOUT, state.session.add_torrent(
                    AddTorrent::from_url(magnet),
                    Some(AddTorrentOptions { list_only: true, paused: true, output_folder: Some(output.to_string_lossy().into_owned()), ..Default::default() }),
                )) => result
                    .map_err(|_| "Timed out while retrieving magnet metadata".to_string())?
                    .map_err(|e| e.to_string()),
            }
        })?;
        match resolved {
            librqbit::AddTorrentResponse::ListOnly(details) => add_new_torrent(
                state,
                AddTorrent::from_bytes(details.torrent_bytes),
                output,
                details.only_files,
            ),
            librqbit::AddTorrentResponse::AlreadyManaged(id, _) => {
                Err(format!("Torrent is already in the list (#{id})"))
            }
            _ => Err("Unexpected magnet response".into()),
        }
    });
    match result {
        Ok(item) => ok_json(item),
        Err(error) => err_json(error),
    }
}

/// # Safety
/// Ненулевые указатели на пути должны ссылаться на C-строки до возврата.
#[no_mangle]
pub unsafe extern "C" fn mt_add_torrent_file(
    path: *const c_char,
    output_dir: *const c_char,
    generation: u64,
) -> *mut c_char {
    let result = with_engine_for(Some(generation), |state| {
        let path = unsafe { cstr_to_string(path) }.ok_or("Invalid torrent file path")?;
        let output = unsafe { cstr_to_string(output_dir) }
            .filter(|s| !s.is_empty())
            .map(PathBuf::from)
            .ok_or("Invalid output directory")?;
        let mut bytes = Vec::new();
        std::fs::File::open(path)
            .and_then(|file| file.take(MAX_TORRENT_BYTES + 1).read_to_end(&mut bytes))
            .map_err(|e| format!("Failed to read torrent file: {e}"))?;
        if bytes.len() as u64 > MAX_TORRENT_BYTES {
            return Err("Torrent metadata exceeds 8 MiB".into());
        }
        librqbit_core::torrent_metainfo::torrent_from_bytes(&bytes)
            .map_err(|e| format!("Invalid torrent metadata: {e}"))?
            .info
            .data
            .validate()
            .map_err(|e| format!("Invalid torrent metadata: {e}"))?;
        add_new_torrent(state, AddTorrent::from_bytes(bytes), output, None)
    });
    match result {
        Ok(item) => ok_json(item),
        Err(error) => err_json(error),
    }
}

#[no_mangle]
pub extern "C" fn mt_torrent_details(id: usize) -> *mut c_char {
    match with_engine(|state| {
        let id = TorrentIdOrHash::Id(id);
        let mut details = state
            .api
            .api_torrent_details(id)
            .map_err(|e| e.to_string())?;
        details.stats = Some(state.api.mgr_handle(id).map_err(|e| e.to_string())?.stats());
        Ok(details)
    }) {
        Ok(details) => ok_json(details),
        Err(error) => err_json(error),
    }
}

#[no_mangle]
pub extern "C" fn mt_list_torrents() -> *mut c_char {
    let res = with_engine(|state| {
        let mut list = state
            .api
            .api_torrent_list_ext(ApiTorrentListOpts { with_stats: true });
        for torrent in &mut list.torrents {
            if let Some(stats) = &mut torrent.stats {
                stats.file_progress.clear();
            }
        }
        Ok(list)
    });

    match res {
        Ok(list) => ok_json(list),
        Err(e) => err_json(e),
    }
}

#[no_mangle]
pub extern "C" fn mt_pause(id: usize, generation: u64) -> *mut c_char {
    let res = with_engine_for(Some(generation), |state| {
        let api = state.api.clone();
        rt()?.block_on(async move {
            let _mutation = state.mutations.lock().await;
            if state.session.cancellation_token().is_cancelled() {
                return Err("Network policy changed".into());
            }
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
pub extern "C" fn mt_resume(id: usize, generation: u64) -> *mut c_char {
    let res = with_engine_for(Some(generation), |state| {
        if !state.online {
            return Err("No network interface permitted".into());
        }
        let api = state.api.clone();
        rt()?.block_on(async move {
            let _mutation = state.mutations.lock().await;
            if state.session.cancellation_token().is_cancelled() {
                return Err("Network policy changed".into());
            }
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
pub extern "C" fn mt_forget(id: usize, generation: u64) -> *mut c_char {
    let res = with_engine_for(Some(generation), |state| {
        let api = state.api.clone();
        rt()?.block_on(async move {
            let _mutation = state.mutations.lock().await;
            if state.session.cancellation_token().is_cancelled() {
                return Err("Network policy changed".into());
            }
            api.api_torrent_action_forget(TorrentIdOrHash::Id(id))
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

/// # Safety
/// Ненулевой указатель на JSON должен ссылаться на C-строку до возврата.
#[no_mangle]
pub unsafe extern "C" fn mt_set_only_files(
    id: usize,
    indices_json: *const c_char,
    generation: u64,
) -> *mut c_char {
    let raw = match unsafe { cstr_to_string(indices_json) } {
        Some(s) => s,
        None => return err_json("Invalid indices_json"),
    };
    let indices: HashSet<usize> = match serde_json::from_str(&raw) {
        Ok(v) => v,
        Err(e) => return err_json(format!("JSON parse error: {e}")),
    };

    let res = with_engine_for(Some(generation), |state| {
        let api = state.api.clone();
        rt()?.block_on(async move {
            let _mutation = state.mutations.lock().await;
            if state.session.cancellation_token().is_cancelled() {
                return Err("Network policy changed".into());
            }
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
pub extern "C" fn mt_set_rate_limits(down_bps: u32, up_bps: u32, generation: u64) -> *mut c_char {
    let res = with_engine_for(Some(generation), |state| {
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

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEST_SEQUENCE: AtomicU64 = AtomicU64::new(0);

    struct TestDirectory(PathBuf);

    impl TestDirectory {
        fn new() -> Self {
            let path = std::env::temp_dir().join(format!(
                "mytorrent-core-test-{}-{}",
                std::process::id(),
                TEST_SEQUENCE.fetch_add(1, Ordering::Relaxed)
            ));
            std::fs::create_dir(&path).unwrap();
            Self(path)
        }
    }

    impl Drop for TestDirectory {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    fn json(ptr: *mut c_char) -> Value {
        let serialized = unsafe { cstr_to_string(ptr) }.unwrap();
        // Все указатели в проверках получены из текущего экземпляра FFI.
        unsafe { mt_free_string(ptr) };
        serde_json::from_str(&serialized).unwrap()
    }

    #[test]
    fn offline_import_preserves_existing_data_and_supplies_file_details() {
        let temp = TestDirectory::new();
        let download = temp.0.join("downloads");
        let download_c = CString::new(download.to_str().unwrap()).unwrap();
        let persist = CString::new(temp.0.join("session").to_str().unwrap()).unwrap();
        mt_invalidate(1);
        let result = json(unsafe {
            mt_init(
                download_c.as_ptr(),
                persist.as_ptr(),
                c"".as_ptr(),
                1,
                0,
                0,
                true,
            )
        });
        assert_eq!(result["ok"], true, "{result}");

        let metainfo = temp.0.join("test.torrent");
        std::fs::write(
            &metainfo,
            b"d4:infod6:lengthi1e4:name7:one.txt12:piece lengthi16384e6:pieces20:xxxxxxxxxxxxxxxxxxxxee",
        ).unwrap();
        let metainfo_c = CString::new(metainfo.to_str().unwrap()).unwrap();
        let existing = download.join("existing");
        std::fs::create_dir(&existing).unwrap();
        std::fs::write(existing.join("one.txt"), b"existing data").unwrap();
        let existing_c = CString::new(existing.to_str().unwrap()).unwrap();

        assert_eq!(
            json(unsafe { mt_add_torrent_file(metainfo_c.as_ptr(), existing_c.as_ptr(), 1) })["ok"],
            false,
        );
        assert_eq!(
            std::fs::read(existing.join("one.txt")).unwrap(),
            b"existing data"
        );

        let malformed = temp.0.join("invalid.torrent");
        std::fs::write(&malformed, b"d4:infod6:lengthi1e4:name7:one.txt12:piece lengthi0e6:pieces20:xxxxxxxxxxxxxxxxxxxxee").unwrap();
        let malformed_path = CString::new(malformed.to_str().unwrap()).unwrap();
        let rejected = download.join("rejected");
        let rejected_path = CString::new(rejected.to_str().unwrap()).unwrap();
        assert_eq!(
            json(unsafe {
                mt_add_torrent_file(malformed_path.as_ptr(), rejected_path.as_ptr(), 1)
            })["ok"],
            false
        );
        assert!(
            !rejected.exists(),
            "invalid metainfo must not create an output directory"
        );

        let unique = CString::new(download.join("unique").to_str().unwrap()).unwrap();
        assert_eq!(
            json(unsafe { mt_add_torrent_file(metainfo_c.as_ptr(), unique.as_ptr(), 0) })["ok"],
            false,
        );
        let added = json(unsafe { mt_add_torrent_file(metainfo_c.as_ptr(), unique.as_ptr(), 1) });
        assert_eq!(added["ok"], true, "{added}");
        let id = added["data"]["id"].as_u64().unwrap() as usize;
        assert_eq!(json(mt_resume(id, 1))["ok"], false);
        assert_eq!(json(mt_forget(id, 0))["ok"], false);
        let details = json(mt_torrent_details(id));
        assert_eq!(details["data"]["files"][0]["name"], "one.txt");
        assert_eq!(details["data"]["files"][0]["included"], true);
        assert!(details["data"]["stats"].is_object());
        assert_eq!(json(mt_forget(id, 1))["ok"], true);
        mt_invalidate(2);
    }
    #[test]
    fn magnet_selection_budget_and_valid_selection() {
        use librqbit_core::magnet::Magnet;
        let base = "magnet:?xt=urn:btih:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
        let valid = Magnet::parse(&format!("{base}&so=0-2,7")).unwrap();
        assert_eq!(valid.get_select_only().unwrap(), vec![0, 1, 2, 7]);
        assert!(Magnet::parse(&format!("{base}&so=0-100000")).is_err());
        assert!(Magnet::parse(&format!("{base}&so=9-2")).is_err());
        assert!(Magnet::parse(&format!("{base}&so=0-99999,100001")).is_err());
    }

    #[test]
    fn malformed_piece_lengths_are_rejected_without_panicking() {
        use librqbit_core::lengths::Lengths;
        use librqbit_core::torrent_metainfo::torrent_from_bytes;
        assert!(Lengths::new(1, 0).is_err());
        assert!(Lengths::new(u64::MAX, 16384).is_err());
        let invalid = b"d4:infod6:lengthi1e4:name7:one.txt12:piece lengthi0e6:pieces20:xxxxxxxxxxxxxxxxxxxxee";
        let meta = torrent_from_bytes(invalid).unwrap();
        assert!(meta.info.data.validate().is_err());
        let bad_hash_count = b"d4:infod6:lengthi16385e4:name7:one.txt12:piece lengthi16384e6:pieces20:xxxxxxxxxxxxxxxxxxxxee";
        assert!(torrent_from_bytes(bad_hash_count)
            .unwrap()
            .info
            .data
            .validate()
            .is_err());
        let valid = b"d4:infod6:lengthi1e4:name7:one.txt12:piece lengthi16384e6:pieces20:xxxxxxxxxxxxxxxxxxxxee";
        assert!(torrent_from_bytes(valid)
            .unwrap()
            .info
            .data
            .validate()
            .is_ok());
    }

    #[test]
    fn ringbuf_skip_and_clear_preserve_cursor_when_destructor_panics() {
        use ringbuf::{storage::Heap, traits::*, LocalRb};
        use std::sync::atomic::AtomicUsize;
        struct Item(Arc<AtomicUsize>, bool);
        impl Drop for Item {
            fn drop(&mut self) {
                let n = self.0.fetch_add(1, Ordering::SeqCst);
                if self.1 && n == 0 {
                    panic!("synthetic destructor panic");
                }
            }
        }
        for clear in [false, true] {
            let drops = Arc::new(AtomicUsize::new(0));
            let mut rb = LocalRb::<Heap<Item>>::new(4);
            assert!(rb.try_push(Item(drops.clone(), true)).is_ok());
            assert!(rb.try_push(Item(drops.clone(), false)).is_ok());
            let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                if clear {
                    rb.clear();
                } else {
                    rb.skip(2);
                }
            }));
            assert!(result.is_err());
            assert_eq!(rb.occupied_len(), 1);
            drop(rb.try_pop().unwrap());
            drop(rb);
            assert_eq!(drops.load(Ordering::SeqCst), 2);
        }
    }

    #[test]
    fn peer_timestamp_is_compatible_with_legacy_rfc3339() {
        let old = r#""2026-12-31T23:07:32.123456Z""#;
        let t: jiff::Timestamp = serde_json::from_str(old).unwrap();
        let again: jiff::Timestamp =
            serde_json::from_str(&serde_json::to_string(&t).unwrap()).unwrap();
        assert_eq!(t, again);
    }
}
