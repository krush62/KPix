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

import 'dart:collection';
import 'dart:math';

import 'package:get_it/get_it.dart';
import 'package:kpix/infra/hotkey_manager.dart';
import 'package:kpix/layer_states/drawing_layer/drawing_layer_state.dart';
import 'package:kpix/layer_states/layer_state.dart';
import 'package:kpix/layer_states/rasterable_layer_state.dart';
import 'package:kpix/layer_states/shading_layer/shading_layer_state.dart';
import 'package:kpix/models/history/history_state_type.dart';
import 'package:kpix/painting/content_raster_set.dart';
import 'package:kpix/painting/itool_painter.dart';
import 'package:kpix/painting/shader_options.dart';
import 'package:kpix/tool_options/line_options.dart';
import 'package:kpix/tool_options/pencil_options.dart';
import 'package:kpix/tool_options/tool_options.dart';
import 'package:kpix/util/helpers/color_helper.dart';
import 'package:kpix/util/helpers/drawing_helper.dart';
import 'package:kpix/util/helpers/geometry_helper.dart';
import 'package:kpix/util/helpers/tool_geometry_helper.dart';
import 'package:kpix/util/typedefs.dart';

class PencilPainter extends IToolPainter
{
  final PencilOptions _options = GetIt.I.get<ToolOptions>().pencilOptions;
  final LineOptions _lineOptions = GetIt.I.get<ToolOptions>().lineOptions;
  final HotkeyManager _hotkeyManager = GetIt.I.get<HotkeyManager>();
  final List<CoordinateSetI> _paintPositions = <CoordinateSetI>[];
  final List<CoordinateSetI> _allPaintPositions = <CoordinateSetI>[];
  CoordinateSetI? _previousCursorPosNorm;
  int _previousToolSize = -1;
  Set<CoordinateSetI> _contentPoints = <CoordinateSetI>{};
  bool _waitingForDump = false;
  final CoordinateColorMap _drawingPixels = HashMap<CoordinateSetI, ColorReference>();
  CoordinateSetI? _lastDrawingPosition;
  bool _isLineDrawing = false;
  bool _hasNewCursorPos = false;
  bool _cursorContentDirty = false;
  bool _lastShadingEnabled = false;
  ShaderDirection _lastShadingDirection = ShaderDirection.left;
  bool _lastShadingCurrentRamp = false;
  ColorReference? _lastColorSelection;


  PencilPainter({required super.painterOptions});

  @override
  void modifiersChanged()
  {
    _cursorContentDirty = true;
  }

  bool get _isInLineMode
  {
    return _hotkeyManager.shiftIsPressed && _lastDrawingPosition != null && _paintPositions.isEmpty && _allPaintPositions.isEmpty;
  }

  @override
  void calculate({required final DrawingParameters drawParams})
  {
    if (drawParams.currentRasterLayer != null)
    {
      final RasterableLayerState rasterLayer = drawParams.currentRasterLayer!;
      if (drawParams.cursorPosNorm != null) {

        _hasNewCursorPos =
            drawParams.cursorPosNorm! != _previousCursorPosNorm ||
            _previousToolSize != _options.size.value ||
            _lastShadingEnabled != shaderOptions.isEnabled.value ||
            _lastShadingCurrentRamp != shaderOptions.onlyCurrentRampEnabled.value ||
            _lastShadingDirection != shaderOptions.shaderDirection.value ||
            _lastColorSelection != paletteState.selectedColor;

        if (_hasNewCursorPos)
        {
          _contentPoints = getRoundSquareContentPoints(shape: _options.shape.value, size: _options.size.value, position: drawParams.cursorPosNorm!);
          _previousCursorPosNorm = CoordinateSetI(x: drawParams.cursorPosNorm!.x, y: drawParams.cursorPosNorm!.y);
          _previousToolSize = _options.size.value;
          _lastShadingEnabled = shaderOptions.isEnabled.value;
          _lastShadingCurrentRamp = shaderOptions.onlyCurrentRampEnabled.value;
          _lastShadingDirection = shaderOptions.shaderDirection.value;
          _lastColorSelection = paletteState.selectedColor;
        }
      }
      if (!_waitingForDump)
      {
        if (drawParams.primaryDown)
        {
          if (rasterLayer.lockState.value != LayerLockState.locked && rasterLayer.visibilityState.value != LayerVisibilityState.hidden)
          {
            if (_hotkeyManager.shiftIsPressed)
            {
              _isLineDrawing = true;
            }
            else if (drawParams.cursorPosNorm != null || _previousCursorPosNorm != null)
            {
              final CoordinateSetI cpn = drawParams.cursorPosNorm != null ? drawParams.cursorPosNorm! : _previousCursorPosNorm!;
              if (_paintPositions.isEmpty || (cpn.isAdjacent(other: _paintPositions[_paintPositions.length - 1], withDiagonal: true) && _hasNewCursorPos))
              {
                final CoordinateSetI drawPos = CoordinateSetI(x: cpn.x, y: cpn.y);
                _paintPositions.add(drawPos);
                _allPaintPositions.add(drawPos);
                _lastDrawingPosition = drawPos;
                //PIXEL PERFECT
                if (_paintPositions.length >= 3)
                {
                  if (_options.pixelPerfect.value &&
                      _paintPositions.last.isDiagonal(other: _paintPositions[_paintPositions.length - 3]))
                  {
                    _paintPositions.removeAt(_paintPositions.length - 2);
                    _allPaintPositions.removeAt(_allPaintPositions.length - 2);
                  }
                }
              }
              else
              {
                final List<CoordinateSetI> bresenLine = bresenham(start: _paintPositions[_paintPositions.length - 1], end: cpn).sublist(1);
                _paintPositions.addAll(bresenLine);
                _allPaintPositions.addAll(bresenLine);
                _lastDrawingPosition = CoordinateSetI.from(other: cpn);
              }
            }
          }

          if (_hasNewCursorPos)
          {
            final List<CoordinateSetI> positions = _options.pixelPerfect.value ? _paintPositions.sublist(0, _paintPositions.length - min(3, _paintPositions.length)) : _paintPositions;
            final Set<CoordinateSetI> paintPoints = getStampedContentPoints(shape: _options.shape.value, size: _options.size.value, positions: positions);
            final Set<CoordinateSetI> mirrorPoints = getMirrorPoints(coords: paintPoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);
            CoordinateColorMap pixelsToDraw = CoordinateColorMap();
            if (rasterLayer is DrawingLayerState)
            {
              pixelsToDraw = getPixelsToDraw(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, selectedColor: paletteState.selectedColor!, selection: documentState.selectionState, shaderOptions: shaderOptions);
            }
            else if (rasterLayer is ShadingLayerState)
            {
              pixelsToDraw = getPixelsToDrawForShading(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, shaderOptions: shaderOptions);
            }

            _drawingPixels.addAll(pixelsToDraw);
            //the stamped positions are done with; on a shading layer, the dump
            //takes the whole stroke from _allPaintPositions
            _paintPositions.removeRange(0, _paintPositions.length - min(3, _paintPositions.length));

            CoordinateColorMap tipPixels = CoordinateColorMap();
            if (_paintPositions.isNotEmpty)
            {
              final Set<CoordinateSetI> additionalPaintPoints = getStampedContentPoints(shape: _options.shape.value, size: _options.size.value, positions: _paintPositions);

              final Set<CoordinateSetI> additionalMirrorPoints = getMirrorPoints(coords: additionalPaintPoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);
              if (rasterLayer is DrawingLayerState)
              {
                tipPixels = getPixelsToDraw(coords: additionalMirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, selectedColor: paletteState.selectedColor!, selection: documentState.selectionState, shaderOptions: shaderOptions);
              }
              else if (rasterLayer is ShadingLayerState)
              {
                tipPixels = getPixelsToDrawForShading(coords: additionalMirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, shaderOptions: shaderOptions);
              }
            }
            updateStrokePreview(settledPixels: pixelsToDraw, tipPixels: tipPixels, currentLayer: rasterLayer);
          }


        }
        else //final dumping
        {
          if (_allPaintPositions.isNotEmpty)
          {
            if (rasterLayer is DrawingLayerState)
            {
              //every position that left _paintPositions while drawing already has
              //its pixels in _drawingPixels, so only the rest is left to add;
              //stamping the whole stroke again costs stroke length times brush area
              final Set<CoordinateSetI> paintPoints = getStampedContentPoints(shape: _options.shape.value, size: _options.size.value, positions: _paintPositions);
              final Set<CoordinateSetI> mirrorPoints = getMirrorPoints(coords: paintPoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);
              _drawingPixels.addAll(getPixelsToDraw(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, selectedColor: paletteState.selectedColor!, selection: documentState.selectionState, shaderOptions: shaderOptions));
              _dumpDrawing(currentLayer: rasterLayer);
              _waitingForDump = true;
            }
            else if (rasterLayer is ShadingLayerState)
            {
              //shading steps add up per pixel, so the whole stroke goes in at once
              final Set<CoordinateSetI> paintPoints = getStampedContentPoints(shape: _options.shape.value, size: _options.size.value, positions: _allPaintPositions);
              final Set<CoordinateSetI> mirrorPoints = getMirrorPoints(coords: paintPoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);
              dumpShading(shadingLayer: rasterLayer, coordinates: mirrorPoints, shaderOptions: shaderOptions, canvasSize: drawParams.canvasSize);
               _drawingPixels.clear();
               _cursorContentDirty = true;
            }
            _paintPositions.clear();
            _allPaintPositions.clear();
          }
          else if (_hotkeyManager.shiftIsPressed && _isLineDrawing)
          {
            final Set<CoordinateSetI> linePoints = _hotkeyManager.controlIsPressed ?
            getIntegerRatioLinePoints(startPos: _lastDrawingPosition!, endPos: drawParams.cursorPosNorm!, size: _options.size.value, angles: _lineOptions.angles, shape: _options.shape.value) :
            getLinePoints(startPos: _lastDrawingPosition!, endPos: drawParams.cursorPosNorm!, size: _options.size.value, shape: _options.shape.value);

            final Set<CoordinateSetI> mirrorPoints = getMirrorPoints(coords: linePoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);
            if (rasterLayer is DrawingLayerState)
            {
              _drawingPixels.addAll(getPixelsToDraw(coords: mirrorPoints, canvasSize: drawParams.canvasSize, currentLayer: rasterLayer, selectedColor: paletteState.selectedColor!, selection: documentState.selectionState, shaderOptions: shaderOptions));
              _dumpDrawing(currentLayer: rasterLayer);
              _waitingForDump = true;
            }
            else if (rasterLayer is ShadingLayerState)
            {
              dumpShading(shadingLayer: rasterLayer, coordinates: mirrorPoints, shaderOptions: shaderOptions, canvasSize: drawParams.canvasSize);
              _drawingPixels.clear();
              _cursorContentDirty = true;
            }
            _lastDrawingPosition = _lineEnd(cursorPos: drawParams.cursorPosNorm!).$1;
          }
          _isLineDrawing = false;
        }
      }
      else if (rasterLayer is DrawingLayerState && rasterLayer.rasterQueue.isEmpty && !rasterLayer.isRasterizing && _waitingForDump)
      {
        _drawingPixels.clear();
        _waitingForDump = false;
      }

      //CURSOR CONTENT
      final bool strokeHasSettled = rasterLayer is! DrawingLayerState || (rasterLayer.rasterQueue.isEmpty && !rasterLayer.isRasterizing);
      if ((_hasNewCursorPos || (_cursorContentDirty && strokeHasSettled)) && drawParams.cursorPosNorm != null)
      {
        CoordinateColorMap cursorPixels = CoordinateColorMap();
        if (_isInLineMode)
        {
          final Set<CoordinateSetI> linePoints = _hotkeyManager.controlIsPressed ?
          getIntegerRatioLinePoints(startPos: _lastDrawingPosition!, endPos: drawParams.cursorPosNorm!, size: _options.size.value, angles: _lineOptions.angles, shape: _options.shape.value) :
          getLinePoints(startPos: _lastDrawingPosition!, endPos: drawParams.cursorPosNorm!, size: _options.size.value, shape: _options.shape.value);

          final Set<CoordinateSetI> mirrorPoints = getMirrorPoints(coords: linePoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);

          if (rasterLayer is DrawingLayerState)
          {
            cursorPixels = getPixelsToDraw(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, selectedColor: paletteState.selectedColor!, selection: documentState.selectionState, shaderOptions: shaderOptions);
          }
          else if (rasterLayer is ShadingLayerState)
          {
            cursorPixels = getPixelsToDrawForShading(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, shaderOptions: shaderOptions);
          }
        }
        else
        {
          final Set<CoordinateSetI> mirrorPoints = getMirrorPoints(coords: _contentPoints, canvasSize: drawParams.canvasSize, symmetryX: drawParams.symmetryHorizontal, symmetryY: drawParams.symmetryVertical);
          if (rasterLayer is DrawingLayerState)
          {
            cursorPixels = getPixelsToDraw(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, selectedColor: paletteState.selectedColor!, selection: documentState.selectionState, shaderOptions: shaderOptions);
          }
          else if (rasterLayer is ShadingLayerState)
          {
            cursorPixels = getPixelsToDrawForShading(coords: mirrorPoints, currentLayer: rasterLayer, canvasSize: drawParams.canvasSize, shaderOptions: shaderOptions);
          }
        }
        rasterizePixels(drawingPixels: cursorPixels, currentLayer: rasterLayer).then((final ContentRasterSet? rasterSet) {
          cursorRaster = rasterSet;
          hasAsyncUpdate = true;
        });
        _hasNewCursorPos = false;
        _cursorContentDirty = false;
      }
      else if (drawParams.cursorPos == null)
      {
        cursorRaster = null;
      }
    }
  }

  void _dumpDrawing({required final DrawingLayerState currentLayer})
  {
    if (_drawingPixels.isNotEmpty)
    {
      commitPixels(layer: currentLayer, pixels: _drawingPixels);
      hasHistoryData = true;
      _cursorContentDirty = true;
      resetContentRaster(currentLayer: currentLayer);
    }
  }




  @override
  void drawCursorOutline({required final DrawingParameters drawParams})
  {
    strokeOutline(drawParams: drawParams, path: pixelOutlinePath(drawParams: drawParams, coords: _contentPoints));
  }

  /// The last pixel of the line mode's line to [cursorPos], and the angle of a snapped line's pattern.
  (CoordinateSetI, double?) _lineEnd({required final CoordinateSetI cursorPos})
  {
    if (!_hotkeyManager.controlIsPressed)
    {
      return (CoordinateSetI.from(other: cursorPos), null);
    }
    final (:CoordinateSetI end, :double angle) = getIntegerRatioLineEnd(startPos: _lastDrawingPosition!, endPos: cursorPos, angles: _lineOptions.angles);
    return (end, angle);
  }

  @override
  void setStatusBarData({required final DrawingParameters drawParams})
  {
      super.setStatusBarData(drawParams: drawParams);
      statusBarData.cursorPos = drawParams.cursorPosNorm;
      if (_isInLineMode && drawParams.cursorPosNorm != null)
      {
        final (CoordinateSetI endPos, double? angle) = _lineEnd(cursorPos: drawParams.cursorPosNorm!);
        setLineStatusBarData(startPos: _lastDrawingPosition!, endPos: endPos, angle: angle);
      }
  }

  @override
  HistoryStateTypeIdentifier get historyIdentifier => HistoryStateTypeIdentifier.toolPen;

  @override
  void reset()
  {
    _paintPositions.clear();
    _allPaintPositions.clear();
    _previousToolSize = -1;
    _contentPoints.clear();
    _waitingForDump = false;
    _drawingPixels.clear();
    discardStrokePreview();
    _lastDrawingPosition = null;
    _isLineDrawing = false;
  }
}
