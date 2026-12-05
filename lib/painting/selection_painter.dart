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

import 'package:flutter/scheduler.dart';
import 'package:get_it/get_it.dart';
import 'package:kpix/infra/hotkey_manager.dart';
import 'package:kpix/layer_states/drawing_layer/drawing_layer_state.dart';
import 'package:kpix/layer_states/layer_state.dart';
import 'package:kpix/models/constraints/tool_select_constraints.dart';
import 'package:kpix/models/status_bar_data.dart';
import 'package:kpix/painting/itool_painter.dart';
import 'package:kpix/tool_options/line_options.dart';
import 'package:kpix/tool_options/select_options.dart';
import 'package:kpix/tool_options/tool_options.dart';
import 'package:kpix/util/helpers/geometry_helper.dart';
import 'package:kpix/util/helpers/tool_geometry_helper.dart';
import 'package:material_ui/material_ui.dart';

class SelectionPainter extends IToolPainter
{
  final CoordinateSetI selectionStart = CoordinateSetI.zero();
  final CoordinateSetI selectionEnd = CoordinateSetI.zero();
  bool hasNewSelection = false;
  final SelectOptions options = GetIt.I.get<ToolOptions>().selectOptions;
  final LineOptions _lineOptions = GetIt.I.get<ToolOptions>().lineOptions;
  final HotkeyManager _hotkeyManager = GetIt.I.get<HotkeyManager>();
  bool movementStarted = false;
  List<CoordinateSetI> polygonPoints = <CoordinateSetI>[];
  bool polygonDown = false;
  final CoordinateSetI _normStartPos = CoordinateSetI.zero();
  final CoordinateSetI _previousCursorPosNorm = CoordinateSetI(x: -1, y: -1);
  Offset _lastStartPos = Offset.zero;
  bool _isStartOnCanvas = false;
  bool _shouldMove = false;
  bool _modifiersDirty = false;

  SelectionPainter({required super.painterOptions});

  @override
  void modifiersChanged()
  {
    _modifiersDirty = true;
  }


  @override
  void calculate({required final DrawingParameters drawParams})
  {
    final double effPxlSize = drawParams.pixelSize / drawParams.pixelRatio;
    if (drawParams.currentRasterLayer != null && drawParams.currentRasterLayer is DrawingLayerState)
    {
      final DrawingLayerState drawingLayer = drawParams.currentRasterLayer! as DrawingLayerState;
      if (_lastStartPos != drawParams.primaryPressStart)
      {
        _normStartPos.x = getClosestPixel(value: drawParams.primaryPressStart.dx - drawParams.offset.dx, pixelSize: effPxlSize);
        _normStartPos.y = getClosestPixel(value: drawParams.primaryPressStart.dy - drawParams.offset.dy, pixelSize: effPxlSize);
        _lastStartPos = drawParams.primaryPressStart;
      }
      if (drawParams.cursorPosNorm != null)
      {



        _isStartOnCanvas = drawParams.primaryDown && drawParams.cursorPos != null;
        if (_isStartOnCanvas)
        {
          _shouldMove = (drawingLayer.lockState.value != LayerLockState.locked && drawingLayer.visibilityState.value != LayerVisibilityState.hidden) &&
              (movementStarted || ((options.mode.value == SelectMode.replace || options.mode.value == SelectMode.add) && documentState.selectionState.selection.contains(coord: _normStartPos) && (options.shape.value != SelectShape.polygon || polygonPoints.isEmpty)));
          if (_shouldMove)
          {
            movementStarted = true;
            documentState.selectionState.setOffset(
              offset: CoordinateSetI(
                x: drawParams.cursorPosNorm!.x - _normStartPos.x,
                y: drawParams.cursorPosNorm!.y - _normStartPos.y,
              ),
              withContent: !(_hotkeyManager.altIsPressed && !_hotkeyManager.shiftIsPressed),
            );
          }
          else
          {
            if (options.shape.value == SelectShape.polygon)
            {
              polygonDown = true;
            }
            else if (options.shape.value == SelectShape.wand)
            {
              selectionEnd.x = drawParams.cursorPosNorm!.x;
              selectionEnd.y = drawParams.cursorPosNorm!.y;
              hasNewSelection = true;
            }
            else if (drawParams.cursorPosNorm!.x != _previousCursorPosNorm.x || drawParams.cursorPosNorm!.y != _previousCursorPosNorm.y || _modifiersDirty)
            {
              _modifiersDirty = false;

              if (hasNewSelection && ((_hotkeyManager.altIsPressed && !_hotkeyManager.shiftIsPressed) || drawParams.stylusButtonDown))
              {
                _normStartPos.x -= _previousCursorPosNorm.x - drawParams.cursorPosNorm!.x;
                _normStartPos.y -= _previousCursorPosNorm.y - drawParams.cursorPosNorm!.y;
              }
              selectionStart.x = min(_normStartPos.x, drawParams.cursorPosNorm!.x);
              selectionStart.y = min(_normStartPos.y, drawParams.cursorPosNorm!.y);
              selectionEnd.x = max(_normStartPos.x, drawParams.cursorPosNorm!.x);
              selectionEnd.y = max(_normStartPos.y, drawParams.cursorPosNorm!.y);

              if (options.keepAspectRatio.value)
              {
                final int width = selectionEnd.x - selectionStart.x;
                final int height = selectionEnd.y - selectionStart.y;
                if (width > height)
                {
                  if (_normStartPos.x < drawParams.cursorPosNorm!.x)
                  {
                    selectionEnd.x = selectionStart.x + height;
                  }
                  else
                  {
                    selectionStart.x = selectionEnd.x - height;
                  }
                }
                else
                {
                  if (_normStartPos.y < drawParams.cursorPosNorm!.y)
                  {
                    selectionEnd.y = selectionStart.y + width;
                  }
                  else
                  {
                    selectionStart.y = selectionEnd.y - width;
                  }
                }
              }
              hasNewSelection = true;

              _previousCursorPosNorm.x = drawParams.cursorPosNorm!.x;
              _previousCursorPosNorm.y = drawParams.cursorPosNorm!.y;
            }
          }
        }
        else if (!drawParams.primaryDown)
        {
          if (movementStarted)
          {
            movementStarted = false;
            _finishMovement();
          }
          if (polygonDown)
          {
            final CoordinateSetI point;
            if (_hotkeyManager.controlIsPressed && polygonPoints.isNotEmpty)
            {
              point = getIntegerRatioSnappedPoint(startPos: polygonPoints.last, endPos: _normStartPos, angles: _lineOptions.angles);
            }
            else
            {
              point = CoordinateSetI(x: _normStartPos.x, y: _normStartPos.y);
            }
            bool isInsideCircle = false;
            if (polygonPoints.isNotEmpty)
            {
              if (point.distanceTo(b: polygonPoints[0]) <= painterOptions.selectionPolygonCircleRadius / drawParams.pixelSize)
              {
                isInsideCircle = true;
              }
            }

            if (polygonPoints.isEmpty || !isInsideCircle)
            {
              polygonPoints.add(point);
              polygonDown = false;
            }
            else
            {
              if (polygonPoints.length > 2)
              {
                hasNewSelection = true;
              }
              else
              {
                polygonDown = false;
              }
            }
          }
        }
        else //NO BUTTON PRESS AND NOT ON CANVAS
        {

        }
      }
    }
  }

  //the history step rebuilds widgets, which must not happen while painting
  void _finishMovement()
  {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks)
    {
      SchedulerBinding.instance.addPostFrameCallback((final Duration _) => documentState.selectionState.finishMovement());
    }
    else
    {
      documentState.selectionState.finishMovement();
    }
  }

  @override
  void drawCursorOutline({required final DrawingParameters drawParams})
  {
    final double effPxlSize = drawParams.pixelSize / drawParams.pixelRatio;
    if (drawParams.cursorPosNorm != null)
    {
      if (_isStartOnCanvas && !_shouldMove && !polygonDown && (options.shape.value == SelectShape.rectangle || options.shape.value == SelectShape.ellipse))
      {
        drawParams.paint.style = PaintingStyle.stroke;
        final CoordinateSetD cursorStartPos = CoordinateSetD(
          x: drawParams.offset.dx + selectionStart.x * effPxlSize,
          y: drawParams.offset.dy +
              selectionStart.y * effPxlSize,);
        final CoordinateSetD cursorEndPos = CoordinateSetD(
          x: drawParams.offset.dx +
              (selectionEnd.x + 1) * effPxlSize,
          y: drawParams.offset.dy +
              (selectionEnd.y + 1) * effPxlSize,);

        drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthLarge;
        drawParams.paint.color = blackToolAlphaColor;

        //RECTANGLE
        if (options.shape.value == SelectShape.rectangle)
        {
          drawParams.canvas.drawRect(Rect.fromLTRB(cursorStartPos.x, cursorStartPos.y, cursorEndPos.x, cursorEndPos.y), drawParams.paint);
          drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthSmall;
          drawParams.paint.color = whiteToolAlphaColor;
          drawParams.canvas.drawRect(Rect.fromLTRB(cursorStartPos.x, cursorStartPos.y, cursorEndPos.x, cursorEndPos.y), drawParams.paint);
        }

        //ELLIPSE
        else if (options.shape.value == SelectShape.ellipse)
        {
          strokeOutline(drawParams: drawParams, path: _ellipseOutline(offset: drawParams.offset, pixelSize: effPxlSize));
        }
      }

      if (!drawParams.primaryDown && (options.shape.value == SelectShape.rectangle || options.shape.value == SelectShape.ellipse))
      {
        final CoordinateSetD cursorPos = CoordinateSetD(
          x: drawParams.offset.dx + drawParams.cursorPosNorm!.x * effPxlSize,
          y: drawParams.offset.dy + drawParams.cursorPosNorm!.y * effPxlSize,);
        drawParams.paint.style = PaintingStyle.stroke;
        drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthLarge;
        drawParams.paint.color = blackToolAlphaColor;
        drawParams.canvas.drawRect(Rect.fromLTRB(cursorPos.x, cursorPos.y, cursorPos.x + effPxlSize, cursorPos.y + effPxlSize), drawParams.paint);
        drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthSmall;
        drawParams.paint.color = whiteToolAlphaColor;
        drawParams.canvas.drawRect(Rect.fromLTRB(cursorPos.x, cursorPos.y, cursorPos.x + effPxlSize, cursorPos.y + effPxlSize), drawParams.paint);
      }
      else if (options.shape.value == SelectShape.polygon)
      {
        final CoordinateSetD cursorPos = CoordinateSetD(
          x: drawParams.offset.dx + (drawParams.cursorPosNorm!.x + 0.5) * effPxlSize,
          y: drawParams.offset.dy + (drawParams.cursorPosNorm!.y + 0.5) * effPxlSize,);

        final Path rhombusPath = Path();
        rhombusPath.moveTo(cursorPos.x - (1 * painterOptions.cursorSize), cursorPos.y);
        rhombusPath.lineTo(cursorPos.x, cursorPos.y - (1 * painterOptions.cursorSize));
        rhombusPath.lineTo(cursorPos.x + (1 * painterOptions.cursorSize), cursorPos.y);
        rhombusPath.lineTo(cursorPos.x, cursorPos.y + (1 * painterOptions.cursorSize));
        rhombusPath.lineTo(cursorPos.x - (1 * painterOptions.cursorSize), cursorPos.y);
        strokeOutline(drawParams: drawParams, path: rhombusPath);
      }
      else if (options.shape.value == SelectShape.wand)
      {
        final CoordinateSetD cursorPos = CoordinateSetD(
          x: drawParams.offset.dx + (drawParams.cursorPosNorm!.x + 0.5) * effPxlSize,
          y: drawParams.offset.dy + (drawParams.cursorPosNorm!.y + 0.5) * effPxlSize,);
        final Path outlinePath = Path();
        outlinePath.moveTo(cursorPos.x + (1 * painterOptions.cursorSize), cursorPos.y);
        outlinePath.lineTo(cursorPos.x + (5 * painterOptions.cursorSize), cursorPos.y + (4 * painterOptions.cursorSize));
        outlinePath.lineTo(cursorPos.x + (4 * painterOptions.cursorSize), cursorPos.y + (5 * painterOptions.cursorSize));
        outlinePath.lineTo(cursorPos.x, cursorPos.y + (1 * painterOptions.cursorSize));
        outlinePath.lineTo(cursorPos.x + (1 * painterOptions.cursorSize), cursorPos.y);

        final Path fillPath = Path();
        fillPath.moveTo(cursorPos.x + (2 * painterOptions.cursorSize), cursorPos.y + (1 * painterOptions.cursorSize));
        fillPath.lineTo(cursorPos.x + (5 * painterOptions.cursorSize), cursorPos.y + (4 * painterOptions.cursorSize));
        fillPath.lineTo(cursorPos.x + (4 * painterOptions.cursorSize), cursorPos.y + (5 * painterOptions.cursorSize));
        fillPath.lineTo(cursorPos.x + (1 * painterOptions.cursorSize), cursorPos.y + (2 * painterOptions.cursorSize));


        drawParams.paint.style = PaintingStyle.stroke;
        drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthLarge;
        drawParams.paint.color = blackToolAlphaColor;
        drawParams.canvas.drawPath(fillPath, drawParams.paint);

        strokeOutline(drawParams: drawParams, path: outlinePath);
      }
    }

  }

  /// Runs along the edges of the pixels the ellipse will select.
  Path _ellipseOutline({required final Offset offset, required final double pixelSize})
  {
    final List<PixelRow> rows = getEllipseRows(start: selectionStart, end: selectionEnd);
    final Path path = Path();
    void corner(final int x, final int y) => path.lineTo(offset.dx + x * pixelSize, offset.dy + y * pixelSize);
    path.moveTo(offset.dx + rows.first.left * pixelSize, offset.dy + rows.first.y * pixelSize);
    for (final PixelRow row in rows)
    {
      corner(row.right + 1, row.y);
      corner(row.right + 1, row.y + 1);
    }
    for (final PixelRow row in rows.reversed)
    {
      corner(row.left, row.y + 1);
      corner(row.left, row.y);
    }
    return path..close();
  }

  @override
  void drawExtras({required final DrawingParameters drawParams}) {
    final double effPxSize = drawParams.pixelSize.toDouble() / drawParams.pixelRatio;
    if (options.shape.value == SelectShape.polygon && polygonPoints.isNotEmpty)
    {
      CoordinateSetI? cursorPosNorm = drawParams.cursorPos != null ?
      CoordinateSetI(
          x: getClosestPixel(
              value: drawParams.cursorPos!.x - drawParams.offset.dx,
              pixelSize: effPxSize,),
          y: getClosestPixel(
              value: drawParams.cursorPos!.y - drawParams.offset.dy,
              pixelSize: effPxSize,),)
          : null;
      if (cursorPosNorm != null && _hotkeyManager.controlIsPressed)
      {
        cursorPosNorm = getIntegerRatioSnappedPoint(startPos: polygonPoints.last, endPos: cursorPosNorm, angles: _lineOptions.angles);
      }
      final CoordinateSetD? cursorPos = cursorPosNorm != null ?
      CoordinateSetD(
          x: drawParams.offset.dx + (cursorPosNorm.x * effPxSize) + (effPxSize / 2),
          y: drawParams.offset.dy + (cursorPosNorm.y * effPxSize) + (effPxSize / 2),)
          : null;


      final Path path = Path();
      for (int i = 0; i < polygonPoints.length; i++)
      {
        if (i == 0)
        {
          path.moveTo((polygonPoints[i].x * effPxSize + (effPxSize / 2)) + drawParams.offset.dx, (polygonPoints[i].y * effPxSize + (effPxSize / 2)) + drawParams.offset.dy);
        }

        if (i < polygonPoints.length - 1)
        {
          path.lineTo((polygonPoints[i + 1].x * effPxSize + (effPxSize / 2)) + drawParams.offset.dx, (polygonPoints[i + 1].y * effPxSize + (effPxSize / 2)) + drawParams.offset.dy);
        }
        else if (cursorPos != null)
        {
          path.lineTo(cursorPos.x, cursorPos.y);
        }
      }

      drawParams.paint.style = PaintingStyle.stroke;
      drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthLarge;
      drawParams.paint.color = blackToolAlphaColor;
      drawParams.canvas.drawCircle(Offset((polygonPoints[0].x * effPxSize + (effPxSize / 2)) + drawParams.offset.dx, (polygonPoints[0].y * effPxSize + (effPxSize / 2)) + drawParams.offset.dy), painterOptions.selectionPolygonCircleRadius, drawParams.paint);
      drawParams.canvas.drawPath(path, drawParams.paint);

      drawParams.paint.strokeWidth = painterOptions.selectionStrokeWidthSmall;
      drawParams.paint.color = whiteToolAlphaColor;
      drawParams.canvas.drawCircle(Offset((polygonPoints[0].x * effPxSize + (effPxSize / 2)) + drawParams.offset.dx, (polygonPoints[0].y * effPxSize + (effPxSize / 2)) + drawParams.offset.dy), painterOptions.selectionPolygonCircleRadius, drawParams.paint);
      drawParams.canvas.drawPath(path, drawParams.paint);
    }
  }

  @override
  void setStatusBarData({required final DrawingParameters drawParams})
  {
    super.setStatusBarData(drawParams: drawParams);
    if (drawParams.cursorPos != null)
    {
      statusBarData.cursorPos = drawParams.cursorPosNorm;
      if ((options.shape.value == SelectShape.rectangle || options.shape.value == SelectShape.ellipse) && drawParams.primaryDown)
      {
        final int width = (selectionStart.x - selectionEnd.x).abs() + 1;
        final int height = (selectionStart.y - selectionEnd.y).abs() + 1;
        statusBarData.aspectRatio = statusBarData.dimension = CoordinateSetI(x: width, y: height);
        statusBarData.diagonal = boxDiagonal(width: width, height: height);
      }
    }
  }

  @override
  CursorInfo? getCursorInfo({required final DrawingParameters drawParams})
  {
    //a single pixel is a click (e.g. deselecting), not a drag
    final bool isDrawingShape = _isStartOnCanvas && !_shouldMove && hasNewSelection && selectionStart != selectionEnd && (options.shape.value == SelectShape.rectangle || options.shape.value == SelectShape.ellipse);
    return isDrawingShape ? CursorInfo.box(startPos: selectionStart, endPos: selectionEnd) : null;
  }

  @override
  void reset()
  {
    _previousCursorPosNorm.x = -1;
    _previousCursorPosNorm.y = -1;
    _normStartPos.x = 0;
    _normStartPos.y = 0;
    selectionStart.x = 0;
    selectionStart.y = 0;
    selectionEnd.x = 0;
    selectionEnd.y = 0;
    hasNewSelection = false;
    movementStarted = false;
    polygonPoints.clear();
    polygonDown = false;
    _isStartOnCanvas = false;
    _shouldMove = false;
    _modifiersDirty = false;
  }
}
