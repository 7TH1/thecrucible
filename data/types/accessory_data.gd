class_name AccessoryData
extends EquipmentData
## IX: an accessory. Its type decides when its passives trigger.

enum Type { EARRING, NECKLACE, RING, BELT, BACKPACK }

const TRIGGERS: Dictionary[Type, PassiveData.Trigger] = {
	Type.EARRING: PassiveData.Trigger.START_OF_BATTLE,
	Type.NECKLACE: PassiveData.Trigger.START_OF_TURN,
	Type.RING: PassiveData.Trigger.ON_HIT,
	Type.BELT: PassiveData.Trigger.WHEN_HIT,
	Type.BACKPACK: PassiveData.Trigger.END_OF_BATTLE,
}

@export var type := Type.RING
