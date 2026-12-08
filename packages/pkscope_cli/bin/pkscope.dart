import 'dart:io';
import 'package:pkscope_cli/pkscope_cli.dart';

Future<void> main(List<String> args) async {
  final code = await runPkScopeCli(args);
  exit(code);
}
