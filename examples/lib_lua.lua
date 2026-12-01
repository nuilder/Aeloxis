-- LuaJIT:  luajit lib_lua.lua   (build lib_python.axis first; use the .dll on Windows, the .so on Linux)
local ffi = require("ffi")
ffi.cdef[[
  int64_t add(int64_t a, int64_t b);
  int64_t fact(int64_t n);
  void axis_main();
  extern int64_t counter;
]]
local lib = ffi.load(ffi.os == "Windows" and "lib_python.dll" or "./lib_python.so")
print(tonumber(lib.add(20, 22)))      -- 42
print(tonumber(lib.fact(10)))         -- 3628800
lib.axis_main()
print(tonumber(lib.counter))          -- 5
