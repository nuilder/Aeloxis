# Build lib_buffers.axis as a Linux .o (then:  ld -shared -o lib_buffers.so lib_buffers.o)  or a Windows .dll
import ctypes
lib = ctypes.CDLL("./lib_buffers.so")           # Windows: ctypes.CDLL(r".\lib_buffers.dll")
for f in ("sum_bytes", "fill", "ask"): getattr(lib, f).restype = ctypes.c_int64
vp = lambda x: ctypes.cast(x, ctypes.c_void_p)
buf = (ctypes.c_ubyte * 8)(1, 2, 3, 4, 5, 6, 7, 8)
print(lib.sum_bytes(vp(buf), ctypes.c_int64(8)))                    # 36   Aeloxis reads Python's buffer
lib.fill(vp(buf), ctypes.c_int64(8), ctypes.c_int64(10)); print(list(buf))   # Aeloxis writes it: [10..17]
CB = ctypes.CFUNCTYPE(ctypes.c_int64, ctypes.c_int64, ctypes.c_int64)
cb = CB(lambda a, b: a * 100 + b)
ctypes.c_int64.in_dll(lib, "callback").value = ctypes.cast(cb, ctypes.c_void_p).value
print(lib.ask(ctypes.c_int64(7)))                                   # 701  Aeloxis calls back into Python
