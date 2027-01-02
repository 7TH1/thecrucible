class_name StatConversion
extends Resource
## Adds a share of a primary stat to a special stat. 25% of 20 Will to Block adds 5% Block.

@export var from := Stats.Primary.WILL
@export_range(0, 200, 1, "suffix:%") var percent := 25
@export var to := Stats.Special.BLOCK
