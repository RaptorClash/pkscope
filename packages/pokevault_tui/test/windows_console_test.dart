import 'package:pokevault_tui/pokevault_tui.dart';
import 'package:test/test.dart';

void main() {
  group('WindowsConsole mode flags & lifecycle', () {
    test('computeRawInputMode clears line/echo/quick-edit and sets VT + mouse when enabled', () {
      // Typical Windows console default: line(0x2) | echo(0x4) | processed(0x1) | quickEdit(0x40) | extended(0x80)
      const typicalDefault = 0x0001 | 0x0002 | 0x0004 | 0x0040 | 0x0080;
      final rawWithMouse = WindowsConsole.computeRawInputMode(
        typicalDefault,
        mouseEnabled: true,
      );

      expect(rawWithMouse & WindowsConsole.enableLineInput, 0);
      expect(rawWithMouse & WindowsConsole.enableEchoInput, 0);
      expect(rawWithMouse & WindowsConsole.enableQuickEditMode, 0);
      expect(rawWithMouse & WindowsConsole.enableVirtualTerminalInput, isNonZero);
      expect(rawWithMouse & WindowsConsole.enableWindowInput, isNonZero);
      expect(rawWithMouse & WindowsConsole.enableExtendedFlags, isNonZero);
      expect(rawWithMouse & WindowsConsole.enableMouseInput, isNonZero);
    });

    test('computeRawInputMode clears mouse flag when mouseEnabled is false', () {
      const withMouse =
          WindowsConsole.enableVirtualTerminalInput | WindowsConsole.enableMouseInput;
      final rawNoMouse = WindowsConsole.computeRawInputMode(
        withMouse,
        mouseEnabled: false,
      );

      expect(rawNoMouse & WindowsConsole.enableMouseInput, 0);
      expect(rawNoMouse & WindowsConsole.enableVirtualTerminalInput, isNonZero);
    });

    test('computeVtOutputMode sets processed output and VT processing', () {
      final outMode = WindowsConsole.computeVtOutputMode(0);
      expect(outMode & WindowsConsole.enableProcessedOutput, isNonZero);
      expect(outMode & WindowsConsole.enableVirtualTerminalProcessing, isNonZero);
    });

    test('enterRawMode, setMouseEnabled, and restore do not throw when stdio is redirected', () {
      final console = WindowsConsole();
      expect(() => console.enterRawMode(mouseEnabled: true), returnsNormally);
      expect(() => console.setMouseEnabled(false), returnsNormally);
      expect(() => console.setMouseEnabled(true), returnsNormally);
      expect(() => console.restore(), returnsNormally);
    });
  });
}
