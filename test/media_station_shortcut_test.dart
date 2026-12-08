import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_station/media_station_plugin.dart';
import 'package:media_station/ui/media_station_dialog.dart';
import 'package:rose_ext/rose_ext.dart';

import 'fake_host.dart';

void main() {
  testWidgets('Alt+K opens the Windows media station once at a time', (
    tester,
  ) async {
    final host = FakeRoseHost();
    final pluginContext = FakeRoseContext(host: host);
    MediaStationPlugin().activate(pluginContext);

    try {
      final shortcut = pluginContext.slots.added[Slots.shortcuts.name]!
          .whereType<ShortcutContribution>()
          .single;
      final activator = shortcut.defaultActivator as SingleActivator;
      expect(activator.trigger, LogicalKeyboardKey.keyK);
      expect(activator.alt, isTrue);
      expect(activator.control || activator.shift || activator.meta, isFalse);

      final command = pluginContext.slots.added[Slots.paletteCommands.name]!
          .whereType<RoseCommand>()
          .singleWhere((command) => command.id == shortcut.commandId);

      late BuildContext windowsContext;
      late BuildContext macContext;
      await tester.pumpWidget(
        Column(
          children: [
            Theme(
              data: ThemeData(platform: TargetPlatform.windows),
              child: Builder(
                builder: (context) {
                  windowsContext = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
            Theme(
              data: ThemeData(platform: TargetPlatform.macOS),
              child: Builder(
                builder: (context) {
                  macContext = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ],
        ),
      );
      final windows = RoseCommandContext(context: windowsContext);
      final mac = RoseCommandContext(context: macContext);
      final panels = <Widget>[];
      final closePanel = Completer<void>();
      host.ui.onShowPanel = (panel) {
        panels.add(panel);
        return closePanel.future;
      };

      expect(command.when!(mac), isFalse);
      await command.run(mac);
      expect(panels, isEmpty);

      expect(command.when!(windows), isTrue);
      final firstOpen = command.run(windows);
      expect(command.when!(windows), isFalse);
      await command.run(windows);
      expect(panels, hasLength(1));
      expect(panels.single, isA<MediaStationDialog>());
      closePanel.complete();
      await firstOpen;

      await command.run(windows);
      expect(panels, hasLength(2));
    } finally {
      pluginContext.disposeAll();
    }
    expect(pluginContext.slots.added[Slots.shortcuts.name], isEmpty);
  });
}
