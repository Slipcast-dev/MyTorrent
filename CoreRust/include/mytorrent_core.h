#ifndef MYTORRENT_CORE_H
#define MYTORRENT_CORE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void mt_free_string(char *ptr);

char *mt_init(const char *default_dir,
              const char *persistence_dir,
              uint32_t down_bps,
              uint32_t up_bps);

char *mt_add_magnet(const char *magnet,
                    const char *output_dir,
                    bool paused);

char *mt_add_torrent_file(const char *path,
                          const char *output_dir,
                          bool paused);

char *mt_list_torrents(void);

char *mt_pause(size_t id);

char *mt_resume(size_t id);

char *mt_delete(size_t id, bool delete_files);

char *mt_set_only_files(size_t id, const char *indices_json);

char *mt_set_rate_limits(uint32_t down_bps, uint32_t up_bps);

#ifdef __cplusplus
}
#endif

#endif /* MYTORRENT_CORE_H */
