import 'package:code_assets/code_assets.dart';
import 'package:flutter_rust_bridge_hooks/flutter_rust_bridge_hooks.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final os = input.config.code.targetOS;
    if (os != OS.android && os != OS.iOS) return;
    await const FlutterRustBridgeNativeAssetsBuilder(
      cratePath: '../crates/face-bridge',
    ).run(input: input, output: output);
  });
}
