class_name ItemData
extends DbEntry
## What every item has. IC: consumable. IW: weapon. IA: armor. IX: accessory.

@export_multiline var flavor := ""
## Price in the shop.
@export var cost := 0
@export var icon: Texture2D
