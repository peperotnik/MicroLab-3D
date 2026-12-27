class_name HudLayout
extends RefCounted
## Where the floating parts of the workshop HUD are, in px from the edges of the window. The window can be as small as 1600 × 900.

const MARGIN_PX: float = 16.0
const TOP_BAR_TOP_PX: float = 10.0
## Panels start below the pills at the top.
const PANEL_TOP_PX: float = 68.0
const DOCK_BOTTOM_PX: float = 14.0
## Kept free at the bottom for the dock. What opens above it ends here.
const DOCK_SPACE_PX: float = 122.0
## Kept free for the control hint where there is no dock, as in the Enclosure Studio.
const HINT_SPACE_PX: float = 52.0
const GAP_PX: float = 10.0
## Width of the panels on both sides.
const SIDE_PANEL_WIDTH_PX: float = 312.0
## The tab that stays at the right edge while the Inspector is hidden.
const EDGE_TAB_PX := Vector2(26.0, 92.0)
