#ifndef MYTORRENT_CORE_H
#define MYTORRENT_CORE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void mt_free_string(char *ptr);
void mt_invalidate(uint64_t generation);

char *mt_init(const char *default_dir,
              const char *persistence_dir,
              const char *interface,
              uint64_t generation,
              uint32_t down_bps,
              uint32_t up_bps,
              bool upload_disabled);

char *mt_add_magnet(const char *magnet,
                    const char *output_dir,
                    uint64_t generation);

char *mt_add_torrent_file(const char *path,
                          const char *output_dir,
                          uint64_t generation);

char *mt_list_torrents(void);
char *mt_torrent_details(size_t id);

char *mt_pause(size_t id, uint64_t generation);

char *mt_resume(size_t id, uint64_t generation);

char *mt_forget(size_t id, uint64_t generation);

char *mt_set_only_files(size_t id, const char *indices_json, uint64_t generation);

char *mt_set_rate_limits(uint32_t down_bps, uint32_t up_bps, uint64_t generation);

#ifdef __cplusplus
}
#endif

#endif /* MYTORRENT_CORE_H */
