import 'dart:ffi';
import 'dart:io';

/// Direct Win32 Console API wrapper (`kernel32.dll`) enabling Virtual Terminal
/// input (`ENABLE_VIRTUAL_TERMINAL_INPUT`) and SGR mouse events on Windows.
///
/// Dart's built-in `stdin.lineMode = false` / `stdin.echoMode = false` do not
/// set `ENABLE_VIRTUAL_TERMINAL_INPUT` or `ENABLE_MOUSE_INPUT` (nor clear
/// `ENABLE_QUICK_EDIT_MODE`), causing Windows Terminal / ConPTY to drop arrow
/// keys, `Shift+Tab`, and mouse clicks before they reach `stdin`.
class WindowsConsole {
  static const int stdInputHandle = -10;
  static const int stdOutputHandle = -11;

  static const int enableProcessedInput = 0x0001;
  static const int enableLineInput = 0x0002;
  static const int enableEchoInput = 0x0004;
  static const int enableWindowInput = 0x0008;
  static const int enableMouseInput = 0x0010;
  static const int enableQuickEditMode = 0x0040;
  static const int enableExtendedFlags = 0x0080;
  static const int enableVirtualTerminalInput = 0x0200;

  static const int enableProcessedOutput = 0x0001;
  static const int enableVirtualTerminalProcessing = 0x0004;

  static const int _lmemZeroinit = 0x0040;

  int? _origInMode;
  int? _origOutMode;
  _Kernel32Bindings? _bindings;

  static int computeRawInputMode(int currentMode, {required bool mouseEnabled}) {
    var mode = currentMode;
    mode &= ~(enableLineInput | enableEchoInput | enableQuickEditMode);
    mode |= enableVirtualTerminalInput | enableWindowInput | enableExtendedFlags;
    if (mouseEnabled) {
      mode |= enableMouseInput;
    } else {
      mode &= ~enableMouseInput;
    }
    return mode;
  }

  static int computeVtOutputMode(int currentMode) {
    return currentMode | enableProcessedOutput | enableVirtualTerminalProcessing;
  }

  _Kernel32Bindings? _ensureBindings() {
    if (!Platform.isWindows) return null;
    if (_bindings != null) return _bindings;
    try {
      _bindings = _Kernel32Bindings();
      return _bindings;
    } catch (_) {
      return null;
    }
  }

  /// Switches Windows console stdin/stdout into VT raw + optional mouse mode.
  void enterRawMode({required bool mouseEnabled}) {
    final k32 = _ensureBindings();
    if (k32 == null) return;

    final inHandle = k32.getStdHandle(stdInputHandle);
    if (inHandle != 0 && inHandle != -1) {
      final mode = _readMode(k32, inHandle);
      if (mode != null) {
        _origInMode ??= mode;
        k32.setConsoleMode(
          inHandle,
          computeRawInputMode(mode, mouseEnabled: mouseEnabled),
        );
      }
    }

    final outHandle = k32.getStdHandle(stdOutputHandle);
    if (outHandle != 0 && outHandle != -1) {
      final mode = _readMode(k32, outHandle);
      if (mode != null) {
        _origOutMode ??= mode;
        k32.setConsoleMode(outHandle, computeVtOutputMode(mode));
      }
    }
  }

  /// Updates `ENABLE_MOUSE_INPUT` on `STD_INPUT_HANDLE` at runtime.
  void setMouseEnabled(bool enabled) {
    final k32 = _ensureBindings();
    if (k32 == null) return;
    final inHandle = k32.getStdHandle(stdInputHandle);
    if (inHandle == 0 || inHandle == -1) return;
    final mode = _readMode(k32, inHandle);
    if (mode == null) return;
    k32.setConsoleMode(
      inHandle,
      computeRawInputMode(mode, mouseEnabled: enabled),
    );
  }

  /// Restores original console modes saved by [enterRawMode].
  void restore() {
    final k32 = _ensureBindings();
    if (k32 == null) return;

    if (_origInMode != null) {
      final inHandle = k32.getStdHandle(stdInputHandle);
      if (inHandle != 0 && inHandle != -1) {
        k32.setConsoleMode(inHandle, _origInMode!);
      }
      _origInMode = null;
    }
    if (_origOutMode != null) {
      final outHandle = k32.getStdHandle(stdOutputHandle);
      if (outHandle != 0 && outHandle != -1) {
        k32.setConsoleMode(outHandle, _origOutMode!);
      }
      _origOutMode = null;
    }
  }

  int? _readMode(_Kernel32Bindings k32, int handle) {
    final ptr = k32.localAlloc(_lmemZeroinit, 4);
    if (ptr == nullptr) return null;
    try {
      final ok = k32.getConsoleMode(handle, ptr);
      return ok != 0 ? ptr.value : null;
    } finally {
      k32.localFree(ptr);
    }
  }
}

class _Kernel32Bindings {
  final DynamicLibrary _lib = DynamicLibrary.open('kernel32.dll');

  late final int Function(int) getStdHandle = _lib
      .lookupFunction<IntPtr Function(Int32), int Function(int)>('GetStdHandle');

  late final int Function(int, Pointer<Uint32>) getConsoleMode = _lib
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)
      >('GetConsoleMode');

  late final int Function(int, int) setConsoleMode = _lib
      .lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
        'SetConsoleMode',
      );

  late final Pointer<Uint32> Function(int, int) localAlloc = _lib
      .lookupFunction<
        Pointer<Uint32> Function(Uint32, IntPtr),
        Pointer<Uint32> Function(int, int)
      >('LocalAlloc');

  late final int Function(Pointer<Uint32>) localFree = _lib
      .lookupFunction<IntPtr Function(Pointer<Uint32>), int Function(Pointer<Uint32>)>(
        'LocalFree',
      );
}
