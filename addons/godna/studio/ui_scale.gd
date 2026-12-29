# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
## Scales the overlay panels down on small screens. They're laid out at full size and drawn scaled, so the layout
## doesn't change; anything that still doesn't fit scrolls.

## At this view size or larger the panels are full size.
const FULL_SIZE := Vector2(1180, 700)
## Smallest scale. Below this they scroll instead, since the text gets hard to read.
const MIN_SCALE := 0.7


## The scale for a panel in a view of this size. With `content_height` it also shrinks to fit the height.
static func of(view: Vector2, content_height := 0.0) -> float:
	var s := minf(view.x / FULL_SIZE.x, view.y / FULL_SIZE.y)
	if content_height > 0.0:
		s = minf(s, view.y / content_height)
	return clampf(s, MIN_SCALE, 1.0)
