import 'dart:io';
import 'package:pokevault_cli/pokevault_cli.dart';

Future<void> main(List<String> args) async {
  final code = await runPokeVaultCli(args);
  exit(code);
}
