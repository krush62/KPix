/*
 * KPix
 * Copyright (C) 2023-2026 krush62 (Andreas Kruschinski)
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:kpix/infra/hotkey_manager.dart';
import 'package:kpix/layer_states/drawing_layer/drawing_layer_state.dart';
import 'package:kpix/models/canvas_state.dart';
import 'package:kpix/models/document_state.dart';
import 'package:kpix/models/kpix_painter_options.dart';
import 'package:kpix/models/palette_state.dart';
import 'package:kpix/models/project_session.dart';
import 'package:kpix/painting/content_raster_set.dart';
import 'package:kpix/painting/itool_painter.dart';
import 'package:kpix/painting/pencil_painter.dart';
import 'package:kpix/painting/shader_options.dart';
import 'package:kpix/tool_options/tool_options.dart';
import 'package:kpix/util/helpers/color_helper.dart';
import 'package:kpix/util/helpers/geometry_helper.dart';
import 'package:kpix/util/typedefs.dart';
import 'package:material_ui/material_ui.dart';

import 'support/painter_harness.dart';
import 'support/selection_harness.dart';

KPixPainterOptions _painterOptions()
{
  return KPixPainterOptions(
    cursorSize: 1.0,
    cursorBorderWidth: 1.0,
    selectionSolidStrokeWidth: 1.0,
    pixelExtension: 0.0,
    selectionPolygonCircleRadius: 1.0,
    selectionStrokeWidthLarge: 1.0,
    selectionStrokeWidthSmall: 1.0,
    backupPainterPollingRateMs: 100,
  );
}

DrawingParameters _params({
  required final ProjectSession projectSession,
  required final CoordinateSetI cursor,
  required final bool primaryDown,
})
{
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  return DrawingParameters(
    offset: Offset.zero,
    canvas: Canvas(recorder),
    paint: Paint(),
    pixelSize: 1,
    canvasSize: GetIt.I.get<CanvasState>().canvasSize,
    drawingSize: const Size(4, 4),
    cursorPos: CoordinateSetD(x: cursor.x.toDouble(), y: cursor.y.toDouble()),
    cursorPosNorm: cursor,
    primaryDown: primaryDown,
    stylusButtonDown: false,
    secondaryDown: false,
    primaryPressStart: Offset.zero,
    pixelRatio: 1.0,
    currentLayer: GetIt.I.get<DocumentState>().timeline.getCurrentLayer()!,
    symmetryHorizontal: null,
    symmetryVertical: null,
    isPlaying: false,
  );
}

Future<void> _tick({
  required final PencilPainter painter,
  required final ProjectSession projectSession,
  required final CoordinateSetI cursor,
  required final bool primaryDown,
}) async
{
  painter.calculate(drawParams: _params(projectSession: projectSession, cursor: cursor, primaryDown: primaryDown));
  await Future<void>.delayed(const Duration(milliseconds: 40));
}

void main()
{
  final CoordinateSetI canvasSize = CoordinateSetI(x: 4, y: 4);
  final CoordinateSetI pixel = CoordinateSetI(x: 1, y: 1);

  testWidgets("the shading preview refreshes after a stroke lands on the same pixel", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: canvasSize, body: (final ProjectSession projectSession) async {
      final ColorReference start = GetIt.I.get<PaletteState>().colorRamps.first.references[1];
      final DrawingLayerState layer = layerAt(projectSession: projectSession, index: 0);
      layer.setDataAll(list: CoordinateColorMapNullable.from(<CoordinateSetI, ColorReference?>{pixel: start}));
      await settle();

      final ShaderOptions shaderOptions = GetIt.I.get<ShaderOptions>();
      shaderOptions.isEnabled.value = true;
      shaderOptions.shaderDirection.value = ShaderDirection.right;
      shaderOptions.onlyCurrentRampEnabled.value = false;

      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());

      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);
      final ContentRasterSet? beforeStroke = painter.cursorRaster;
      expect(beforeStroke, isNotNull, reason: "setup: the preview was computed for the pixel under the cursor");

      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);
      expect(layer.getDataEntry(coord: pixel), isNot(start), reason: "setup: the stroke shaded the pixel");

      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);

      expect(painter.cursorRaster, isNot(same(beforeStroke)),
          reason: "the pixel under the cursor changed, so the preview has to be computed again",);
    },);
  });

  testWidgets("the preview waits for the stroke to land before refreshing", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: canvasSize, body: (final ProjectSession projectSession) async {
      final ColorReference start = GetIt.I.get<PaletteState>().colorRamps.first.references[1];
      final DrawingLayerState layer = layerAt(projectSession: projectSession, index: 0);
      layer.setDataAll(list: CoordinateColorMapNullable.from(<CoordinateSetI, ColorReference?>{pixel: start}));
      await settle();

      final ShaderOptions shaderOptions = GetIt.I.get<ShaderOptions>();
      shaderOptions.isEnabled.value = true;
      shaderOptions.shaderDirection.value = ShaderDirection.right;
      shaderOptions.onlyCurrentRampEnabled.value = false;

      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());
      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);
      final ContentRasterSet? beforeStroke = painter.cursorRaster;

      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);

      layer.isRasterizing = true;
      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);
      expect(painter.cursorRaster, same(beforeStroke),
          reason: "the stroke is still in flight; swapping the preview now shows the next shade over a stroke that has not landed",);

      layer.isRasterizing = false;
      await settle();
      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);

      expect(painter.cursorRaster, isNot(same(beforeStroke)),
          reason: "once the stroke has landed the preview catches up",);
    },);
  });

  testWidgets("a preview that has nothing to react to is left alone", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: canvasSize, body: (final ProjectSession projectSession) async {
      final ColorReference start = GetIt.I.get<PaletteState>().colorRamps.first.references[1];
      final DrawingLayerState layer = layerAt(projectSession: projectSession, index: 0);
      layer.setDataAll(list: CoordinateColorMapNullable.from(<CoordinateSetI, ColorReference?>{pixel: start}));
      await settle();

      final ShaderOptions shaderOptions = GetIt.I.get<ShaderOptions>();
      shaderOptions.isEnabled.value = true;
      shaderOptions.shaderDirection.value = ShaderDirection.right;

      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());
      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);
      final ContentRasterSet? first = painter.cursorRaster;

      await _tick(painter: painter, projectSession: projectSession, cursor: pixel, primaryDown: false);

      expect(painter.cursorRaster, same(first),
          reason: "an idle frame with the cursor unmoved must not rebuild the preview every tick",);
    },);
  });

  testWidgets("pressing shift shows the line preview without moving the cursor", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: canvasSize, body: (final ProjectSession projectSession) async {
      GetIt.I.get<ToolOptions>().pencilOptions.size.value = 1;
      final HotkeyManager hotkeyManager = GetIt.I.get<HotkeyManager>();
      final CoordinateSetI lineStart = CoordinateSetI(x: 0, y: 0);
      final CoordinateSetI lineEnd = CoordinateSetI(x: 3, y: 3);

      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());
      await _tick(painter: painter, projectSession: projectSession, cursor: lineStart, primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: lineStart, primaryDown: false);
      await settle();
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      expect(painter.cursorRaster?.size, CoordinateSetI(x: 1, y: 1), reason: "setup: without shift the preview is the pencil tip");

      painter.hasAsyncUpdate = false;
      hotkeyManager.shiftNotifier.value = true;
      expect(painter.hasAsyncUpdate, isTrue,
          reason: "the canvas only repaints on request, so pressing shift has to ask for one",);

      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      //the start pixel already has the color, so the preview covers (1,1) to (3,3)
      expect(painter.cursorRaster?.offset, CoordinateSetI(x: 1, y: 1), reason: "the line preview shows up without the cursor moving");
      expect(painter.cursorRaster?.size, CoordinateSetI(x: 3, y: 3), reason: "the line preview shows up without the cursor moving");

      hotkeyManager.shiftNotifier.value = false;
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      expect(painter.cursorRaster?.size, CoordinateSetI(x: 1, y: 1), reason: "releasing shift brings the tip back");
    },);
  });

  testWidgets("the line mode puts the line's measurements into the status bar", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: canvasSize, body: (final ProjectSession projectSession) async {
      GetIt.I.get<ToolOptions>().pencilOptions.size.value = 1;
      final HotkeyManager hotkeyManager = GetIt.I.get<HotkeyManager>();
      final CoordinateSetI lineStart = CoordinateSetI(x: 0, y: 1);
      final CoordinateSetI lineEnd = CoordinateSetI(x: 3, y: 3);

      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());
      await _tick(painter: painter, projectSession: projectSession, cursor: lineStart, primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: lineStart, primaryDown: false);
      await settle();
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      painter.setStatusBarData(drawParams: _params(projectSession: projectSession, cursor: lineEnd, primaryDown: false));
      expect(painter.statusBarData.dimension, isNull, reason: "setup: without shift there is no line to measure");

      hotkeyManager.shiftNotifier.value = true;
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      painter.setStatusBarData(drawParams: _params(projectSession: projectSession, cursor: lineEnd, primaryDown: false));

      expect(painter.statusBarData.cursorPos, lineEnd);
      expect(painter.statusBarData.dimension, CoordinateSetI(x: 4, y: 3));
      expect(painter.statusBarData.diagonal, closeTo(lineLength(startPos: lineStart, endPos: lineEnd), 1e-9));
      expect(painter.statusBarData.aspectRatio, CoordinateSetI(x: 4, y: 3));
      expect(painter.statusBarData.angle, closeTo(atan2(2, 3) * 180 / pi, 1e-9), reason: "the angle is measured from the last drawn pixel to the cursor");

      hotkeyManager.shiftNotifier.value = false;
      painter.setStatusBarData(drawParams: _params(projectSession: projectSession, cursor: lineEnd, primaryDown: false));
      expect(painter.statusBarData.dimension, isNull, reason: "releasing shift leaves the line mode");
      expect(painter.statusBarData.angle, isNull, reason: "releasing shift leaves the line mode");
    },);
  });

  testWidgets("a snapped line is measured as it is drawn", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: CoordinateSetI(x: 20, y: 16), body: (final ProjectSession projectSession) async {
      GetIt.I.get<ToolOptions>().pencilOptions.size.value = 1;
      final HotkeyManager hotkeyManager = GetIt.I.get<HotkeyManager>();
      final DrawingLayerState layer = layerAt(projectSession: projectSession, index: 0);
      final CoordinateSetI cursor = CoordinateSetI(x: 10, y: 7);
      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());
      await _tick(painter: painter, projectSession: projectSession, cursor: CoordinateSetI(x: 2, y: 2), primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: CoordinateSetI(x: 2, y: 2), primaryDown: false);
      await settle();

      hotkeyManager.shiftNotifier.value = true;
      hotkeyManager.controlNotifier.value = true;
      await _tick(painter: painter, projectSession: projectSession, cursor: cursor, primaryDown: false);
      painter.setStatusBarData(drawParams: _params(projectSession: projectSession, cursor: cursor, primaryDown: false));
      final CoordinateSetI? measured = painter.statusBarData.dimension;
      final double? angle = painter.statusBarData.angle;

      await _tick(painter: painter, projectSession: projectSession, cursor: cursor, primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: cursor, primaryDown: false);
      await settle();
      final Iterable<CoordinateSetI> points = colorsOf(layer: layer).keys;

      expect(measured, CoordinateSetI(
        x: points.map((final CoordinateSetI p) => p.x).reduce(max) - points.map((final CoordinateSetI p) => p.x).reduce(min) + 1,
        y: points.map((final CoordinateSetI p) => p.y).reduce(max) - points.map((final CoordinateSetI p) => p.y).reduce(min) + 1,),);
      expect(angle, closeTo(atan2(1, 2) * 180 / pi, 1e-9), reason: "8:5 snaps to 2:1");
      hotkeyManager.controlNotifier.value = false;
      hotkeyManager.shiftNotifier.value = false;
    },);
  });

  testWidgets("the next line starts where a wide line ended", (final WidgetTester tester) async {
    await withProject(tester: tester, canvasSize: CoordinateSetI(x: 20, y: 16), body: (final ProjectSession projectSession) async {
      GetIt.I.get<ToolOptions>().pencilOptions.size.value = 3;
      final HotkeyManager hotkeyManager = GetIt.I.get<HotkeyManager>();
      final CoordinateSetI lineEnd = CoordinateSetI(x: 8, y: 2);
      final CoordinateSetI cursor = CoordinateSetI(x: 8, y: 6);
      final PencilPainter painter = PencilPainter(painterOptions: _painterOptions());
      await _tick(painter: painter, projectSession: projectSession, cursor: CoordinateSetI(x: 2, y: 2), primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: CoordinateSetI(x: 2, y: 2), primaryDown: false);
      await settle();

      hotkeyManager.shiftNotifier.value = true;
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: true);
      await _tick(painter: painter, projectSession: projectSession, cursor: lineEnd, primaryDown: false);
      await settle();
      await _tick(painter: painter, projectSession: projectSession, cursor: cursor, primaryDown: false);
      painter.setStatusBarData(drawParams: _params(projectSession: projectSession, cursor: cursor, primaryDown: false));

      expect(painter.statusBarData.dimension, CoordinateSetI(x: 1, y: 5), reason: "measured from the end of the last line, not from the edge of its brush");
      hotkeyManager.shiftNotifier.value = false;
    },);
  });
}
