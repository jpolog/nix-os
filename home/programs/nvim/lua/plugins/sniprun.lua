-- Run code snippets in-buffer. Its install script downloads a prebuilt
-- x86_64-Linux binary; on macOS it would need a Rust toolchain, so Linux only.
return {
  {
    "michaelb/sniprun",
    branch = "master",
    cond = vim.fn.has("linux") == 1,
    build = "sh ./install.sh",
    cmd = { "SnipRun", "SnipInfo", "SnipReset", "SnipClose" },
    opts = { display = { "Terminal", "VirtualTextOk" } },
  },
}
