thread_id: 019ec047-fc79-7000-a030-46ff1cf4c997
updated_at: 1781343009

Created a Nix-based Docker sandbox wrapper for Oh My Pi (OMP) that isolates file access to mounted directories. Two commands: `omp` (standard, unsandboxed) and `pp` (sandboxed via Docker container with workspace mounted at /workspace). Supports mid-session extra mounts via PI_EXTRA_MOUNTS env var and custom Docker images via PI_SANDBOX_IMAGE.
