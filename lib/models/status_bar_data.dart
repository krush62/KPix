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

import 'package:kpix/util/helpers/geometry_helper.dart';

/// The measurements a tool reports while it is being dragged.
class StatusBarData
{
  CoordinateSetI? cursorPos;
  CoordinateSetI? dimension;
  /// A box's diagonal or a line's length.
  double? diagonal;
  CoordinateSetI? aspectRatio;
  double? angle;
}

/// The measurements a tool shows next to the cursor while it is in use.
class CursorInfo
{
  final CoordinateSetI? dimension;
  final double? length;
  final double? angle;

  /// Pixel extent of the box spanned by [startPos] and [endPos].
  CursorInfo.box({required final CoordinateSetI startPos, required final CoordinateSetI endPos}) :
      dimension = CoordinateSetI(x: (endPos.x - startPos.x).abs() + 1, y: (endPos.y - startPos.y).abs() + 1),
      length = null,
      angle = null;

  /// Length and angle of the line from pixel [startPos] to pixel [endPos], measured like the status bar does.
  /// A snapped line passes the [angle] of its pattern.
  CursorInfo.line({required final CoordinateSetI startPos, required final CoordinateSetI endPos, final double? angle}) :
      dimension = null,
      length = lineLength(startPos: startPos, endPos: endPos),
      angle = angle ?? calculateAngle(startPos: startPos, endPos: endPos);
}
