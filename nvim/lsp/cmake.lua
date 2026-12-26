---@brief
---
--- https://github.com/neocmakelsp/neocmakelsp
---
--- CMake LSP Implementation

return {
  cmd = { "neocmakelsp", "stdio" },
  filetypes = { "cmake" },
  root_markers = {
    ".neocmake.toml",
    "CMakePresets.json",
    "CTestConfig.cmake",
    ".git",
    "build",
    "cmake",
    "CMakeLists.txt",
  },
}
