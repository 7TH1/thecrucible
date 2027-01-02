class_name CharacterData
extends DbEntry
## CH: a playable character. Characters have starting stats only, all growth comes from classes. "text" is their bio.

@export var archetype := ""
@export var portrait: Texture2D
## Shirt, hair and skin of the placeholder paper doll.
@export var colors: Array[Color] = []
@export var starting_class: ClassData

@export_group("Level 1 stats")
@export var health := 50
@export var stats: Dictionary[Stats.Primary, int] = {}

@export_group("Passives")
## PH passives that belong to this character alone. None yet.
@export var passives: Array[PassiveData] = []

@export_group("Starting gear")
## Gear the character's class doesn't allow is ignored.
@export var weapon: WeaponData
@export var armor: ArmorData
@export var accessory: AccessoryData


## How cutscene files refer to this character.
func script_name() -> String:
	return name.to_lower()


func gear() -> Array[EquipmentData]:
	var result: Array[EquipmentData] = []
	for item: EquipmentData in [weapon, armor, accessory]:
		if item != null:
			result.append(item)
	return result
