# Marginator

A WoW Forever addon that ranks recipes by profit and walks a batch through buying, banking and crafting.

## Language

**Overlay**:
The Marginator frame laid over the profession window's crafting page, with the Craft today, All recipes and Queue tabs.
_Avoid_: panel, view (the code uses "view" for one tab's list)

**Tracker**:
The compact floating frame that shows the running batch's errands and progress while the overlay is hidden.
_Avoid_: queue window

**Strip**:
The global `ProfessionsFrameTabSideBar` beside the profession window, shared by several addons' tabs; only one addon's panel is open at a time.
_Avoid_: sidebar; Forever's own profession icons (`ProfessionsFrame.Professions<key>Tab`) are not the strip

**Batch running**:
A queue exists and at least one item still has crafts remaining.
_Avoid_: active queue
