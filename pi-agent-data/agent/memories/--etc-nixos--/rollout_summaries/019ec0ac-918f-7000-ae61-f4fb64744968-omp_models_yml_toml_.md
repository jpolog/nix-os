thread_id: 019ec0ac-918f-7000-ae61-f4fb64744968
updated_at: 1781349376

Fixed OMP startup error caused by models.yml using TOML syntax instead of YAML. Converted [section] headers to nested objects, key=value to key:value, and TOML arrays to YAML lists.
