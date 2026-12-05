import 'dart:ffi';
import 'dart:io';

typedef _EnumProc = Int32 Function(IntPtr hwnd, IntPtr lParam);

const _wmClose = 0x0010;
const _lmemZeroInit = 0x0040;

final class _LocalAlloc implements Allocator {
  const _LocalAlloc();

  static final _alloc = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<IntPtr Function(Uint32, IntPtr), int Function(int, int)>('LocalAlloc');
  static final _free = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<IntPtr Function(IntPtr), int Function(int)>('LocalFree');

  @override
  Pointer<T> allocate<T extends NativeType>(int byteCount, {int? alignment}) =>
      Pointer<T>.fromAddress(_alloc(_lmemZeroInit, byteCount));

  @override
  void free(Pointer pointer) {
    _free(pointer.address);
  }
}

// Posts WM_CLOSE to every visible top-level window owned by one of [pids] and
// returns how many were asked. Windows only.
int postWindowClose(Set<int> pids) {
  if (!Platform.isWindows || pids.isEmpty) return 0;
  const alloc = _LocalAlloc();
  final user32 = DynamicLibrary.open('user32.dll');
  final enumWindows = user32.lookupFunction<
      Int32 Function(Pointer<NativeFunction<_EnumProc>>, IntPtr),
      int Function(Pointer<NativeFunction<_EnumProc>>, int)>('EnumWindows');
  final owner = user32.lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>),
      int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');
  final visible =
      user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindowVisible');
  final post = user32.lookupFunction<Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
      int Function(int, int, int, int)>('PostMessageW');
  final pidOut = alloc<Uint32>();
  var asked = 0;
  final callback = NativeCallable<_EnumProc>.isolateLocal((int hwnd, int _) {
    if (visible(hwnd) != 0) {
      owner(hwnd, pidOut);
      if (pids.contains(pidOut.value)) {
        post(hwnd, _wmClose, 0, 0);
        asked++;
      }
    }
    return 1;
  }, exceptionalReturn: 0);
  try {
    enumWindows(callback.nativeFunction, 0);
  } finally {
    callback.close();
    alloc.free(pidOut);
  }
  return asked;
}
