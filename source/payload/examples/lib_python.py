import ctypes, sys, os
here = os.path.dirname(os.path.abspath(__file__))
name = "lib_python.dll" if sys.platform == "win32" else "lib_python.so"
lib = ctypes.CDLL(os.path.join(here, name))
for f in ("add", "fact", "bump", "axis_main"):
    getattr(lib, f).restype = ctypes.c_int64
counter = ctypes.c_int64.in_dll(lib, "counter")
total = ctypes.c_int64.in_dll(lib, "total")
print(lib.add(20, 22))          # 42
print(lib.fact(10))             # 3628800
lib.axis_main()                 # runs the top level: total = add(counter, 10)
print(counter.value, total.value)   # 5 15
counter.value = 100             # write a pub variable from Python
print(lib.bump(1))              # 101
