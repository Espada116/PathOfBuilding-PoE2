-- Path of Building
--
-- Module: Plain Terms
-- Plain wording for the numbers in the side bar and the Calcs tab: what each one means, and
-- the full spelling of the abbreviated labels.
--

local PlainTerms = { }

-- What each output value means, by output name. Shown when pointing at a number.
PlainTerms.stats = {
	-- Damage
	AverageHit = "How much one hit deals on average, critical hits included, before misses are counted.",
	AverageDamage = "How much one use of the skill deals on average, once critical hits and misses are counted.",
	AverageBurstDamage = "How much one full burst of the skill deals on average.",
	Speed = "How many times you use the skill each second.",
	HitSpeed = "How many times the skill hits each second.",
	WarcryCastTime = "How long the warcry takes to use.",
	ChannelTime = "How long you need to channel before the skill is released.",
	ChannelTimeToTrigger = "How long you need to channel before the skill is triggered.",
	FiringRate = "How many bolts you fire each second, not counting reloads.",
	ReloadTime = "How long it takes to reload your crossbow.",
	TotemPlacementTime = "How long it takes to place one totem.",
	TrapThrowingTime = "How long it takes to throw one trap.",
	MineLayingTime = "How long it takes to throw one mine.",
	PreEffectiveCritChance = "How often a hit is a critical hit, before misses are counted.",
	CritChance = "How often you land a critical hit, once misses and other effects are counted.",
	CritBifurcates = "How often a critical hit counts its extra damage twice.",
	CritMultiplier = "How much damage a critical hit deals compared to a normal hit. 200% is double damage.",
	HitChance = "How often your attacks hit instead of missing. More accuracy raises it.",
	AccuracyHitChanceUncapped = "Your chance to hit if it could go over 100%. The part above 100% is spare accuracy.",
	Accuracy = "The higher your accuracy, the less often your attacks miss.",
	TotalDPS = "Damage each second from hits alone, against the enemy set in Config.",
	TotalDot = "Damage each second from the skill's own damage over time.",
	WithDotDPS = "Damage each second from hits and damage over time together.",
	BleedDPS = "Damage each second from the Bleeding you cause.",
	WithBleedDPS = "Damage each second from hits and Bleeding together.",
	IgniteDPS = "Damage each second from the Ignites you cause.",
	WithIgniteDPS = "Damage each second from hits and Ignites together.",
	PoisonDPS = "Damage each second from the Poison you cause.",
	WithPoisonDPS = "Damage each second from hits and Poison together.",
	TotalDotDPS = "Damage each second from every kind of damage over time.",
	ImpaleDPS = "Extra damage from Impale, which stores part of a hit and deals it again on later hits.",
	CullingDPS = "Extra damage from finishing off enemies that are already low on life.",
	CombinedDPS = "Everything the skill does each second: hits, ailments and other damage over time.",
	CombinedAvg = "Everything one use of the skill does: the hit, ailments and other damage over time.",
	FullDPS = "The damage of every skill you ticked \"Include in Full DPS\" for, added together.",
	Cooldown = "How long you wait before you can use the skill again.",
	AreaOfEffectRadiusMetres = "How far the skill reaches from its centre, in metres.",
	ActiveMinionLimit = "How many of these minions you can have at once.",
	-- Costs
	ManaCost = "Mana spent on each use of the skill.",
	ManaPerSecondCost = "Mana spent each second while you keep using the skill. Compare it with your Mana Regen.",
	LifeCost = "Life spent on each use of the skill.",
	LifePerSecondCost = "Life spent each second while you keep using the skill.",
	ESCost = "Energy Shield spent on each use of the skill.",
	RageCost = "Rage spent on each use of the skill.",
	-- Attributes
	Str = "Needed for armour, maces and red gems. Also gives Life.",
	Dex = "Needed for evasion gear, bows and green gems. Also gives Accuracy.",
	Int = "Needed for energy shield gear, staves and blue gems. Also gives Mana.",
	ReqStr = "The most Strength any of your items or gems asks for. You have less than this.",
	ReqDex = "The most Dexterity any of your items or gems asks for. You have less than this.",
	ReqInt = "The most Intelligence any of your items or gems asks for. You have less than this.",
	-- Survival
	TotalEHP = "How much enemy damage you can take before you die, once resistances, armour, evasion, block and the rest have done their work. Higher is safer.",
	PhysicalMaximumHitTaken = "The biggest single Physical hit you would survive from full life. Armour helps here.",
	FireMaximumHitTaken = "The biggest single Fire hit you would survive from full life.",
	ColdMaximumHitTaken = "The biggest single Cold hit you would survive from full life.",
	LightningMaximumHitTaken = "The biggest single Lightning hit you would survive from full life.",
	ChaosMaximumHitTaken = "The biggest single Chaos hit you would survive from full life.",
	Life = "How much damage you can take before you die.",
	["Spec:LifeInc"] = "How much your passive tree increases your Life.",
	LifeUnreserved = "The Life left over after skills that keep part of it set aside.",
	LifeRecoverable = "The most Life you can recover to.",
	LifeRegenRecovery = "Life you get back each second.",
	LifeLeechGainRate = "Life you get back each second from the damage you deal.",
	LifeLeechGainPerHit = "Life you get back from one hit.",
	Mana = "What most skills cost to use.",
	["Spec:ManaInc"] = "How much your passive tree increases your Mana.",
	ManaUnreserved = "The Mana left over after skills that keep part of it set aside.",
	ManaRegenRecovery = "Mana you get back each second.",
	ManaLeechGainRate = "Mana you get back each second from the damage you deal.",
	ManaLeechGainPerHit = "Mana you get back from one hit.",
	EnergyShield = "A second pool of health that is hit before your Life. It refills if you avoid damage for a moment.",
	["Spec:EnergyShieldInc"] = "How much your passive tree increases your Energy Shield.",
	EnergyShieldRecoveryCap = "The most Energy Shield you can recover to.",
	EnergyShieldRegenRecovery = "Energy Shield you get back each second.",
	EnergyShieldLeechGainRate = "Energy Shield you get back each second from the damage you deal.",
	EnergyShieldLeechGainPerHit = "Energy Shield you get back from one hit.",
	Spirit = "Pays for skills that stay on, such as heralds, auras and minions.",
	SpiritUnreserved = "The Spirit you still have free for more skills that stay on.",
	Ward = "An extra pool that takes damage for you.",
	Rage = "The most Rage you can have. Rage raises your attack damage.",
	RageRegenRecovery = "Rage you get back each second.",
	TotalBuildDegen = "Damage you take each second from your own build.",
	TotalNetRegen = "What you recover each second after your own build's damage to you is taken off.",
	NetLifeRegen = "Life you gain or lose each second once everything is counted.",
	NetManaRegen = "Mana you gain or lose each second once everything is counted.",
	NetEnergyShieldRegen = "Energy Shield you gain or lose each second once everything is counted.",
	-- Mitigation
	Evasion = "The higher this is, the more often enemy attacks miss you.",
	["Spec:EvasionInc"] = "How much your passive tree increases your Evasion.",
	EvadeChance = "How often an enemy attack misses you.",
	MeleeEvadeChance = "How often an enemy's melee attack misses you.",
	ProjectileEvadeChance = "How often an enemy's projectile attack misses you.",
	DeflectionRating = "The higher this is, the more often you deflect a hit.",
	DeflectChance = "How often you deflect a hit, which makes it deal less damage.",
	Armour = "Lowers the Physical damage of hits. It works best against many small hits.",
	["Spec:ArmourInc"] = "How much your passive tree increases your Armour.",
	PhysicalDamageReduction = "How much of a typical Physical hit is stopped by your armour and other effects.",
	EffectiveBlockChance = "How often you block a hit, so it deals no damage.",
	EffectiveSpellBlockChance = "How often you block a spell, so it deals no damage.",
	-- Movement and utility
	EffectiveMovementSpeedMod = "How much faster than normal you move.",
	MovementSpeedWhileUsingSkill = "How your speed changes while you are using the skill.",
	PresenceRadiusMetres = "How far your auras reach. Allies and enemies this close are in your Presence.",
}

-- Labels that can't be spelled out one word at a time
local wholeLabels = {
	["MH Eff. DPS Mod"] = "Main Hand DPS Multiplier",
	["OH Eff. DPS Mod"] = "Off Hand DPS Multiplier",
	["Effective DPS Mod"] = "DPS Multiplier",
	["2 Add. Proj. Chance"] = "2 Extra Projectiles Chance",
	["% to not Consume"] = "Chance to not Consume",
	["Arm. as Deflection"] = "Armour as Deflection",
	["AncestralEmpower+"] = "Extra Empowered Attacks",
	["Avoid All Dmg Ch."] = "Avoid All Damage Chance",
	["FasterRecoup"] = "Faster Recoup",
	["IIQ for Normal Mobs"] = "Normal Monster Quantity",
	["IIR for Magic Mobs"] = "Magic Monster Rarity",
	["Light Recoup"] = "Lightning Recoup",
	["Phys. Dmg. Reduct"] = "Physical Reduction",
	["Added Min"] = "Added Minimum",
	["Added Max"] = "Added Maximum",
	["Max"] = "Maximum",
	["MH Att. per second"] = "Main Hand Attacks per second",
	["OH Att. per second"] = "Off Hand Attacks per second",
	["Dmg. Mit. Regen"] = "Regen from Mitigation",
	["Corr Blood Immune"] = "Corrupted Blood Immune",
}

local words = {
	["MH"] = "Main Hand",
	["OH"] = "Off Hand",
	["ES"] = "Energy Shield",
	["MS"] = "Movement Speed",
	["Eff."] = "Effective",
	["Mod"] = "Multiplier",
	["Mod."] = "Multiplier",
	["Mult."] = "Multiplier",
	["DMG"] = "Damage",
	["Dmg"] = "Damage",
	["Dmg."] = "Damage",
	["Att."] = "Attack",
	["Inc."] = "Increased",
	["Ch."] = "Chance",
	["Ail."] = "Ailment",
	["Thresh."] = "Threshold",
	["K.B."] = "Knockback",
	["Dist."] = "Distance",
	["Proj"] = "Projectile",
	["Proj."] = "Projectile",
	["Res"] = "Resistance",
	["Resist"] = "Resistance",
	["Str."] = "Strength",
	["Dex."] = "Dexterity",
	["Int."] = "Intelligence",
	["Req"] = "Requirement",
	["Phys"] = "Physical",
	["Phys."] = "Physical",
	["Ele"] = "Elemental",
	["Ddg."] = "Dodge",
	["Eva."] = "Evasion",
	["Avg."] = "Average",
	["Max."] = "Maximum",
	["Dur."] = "Duration",
	["Deton."] = "Detonation",
	["Trigg."] = "Trigger",
	["Weap."] = "Weapon",
	["Light."] = "Lightning",
	["DoT"] = "Damage over Time",
	["Sust."] = "Sustainable",
	["Prevent."] = "Prevention",
	["Anc."] = "Ancestral",
	["Reduct"] = "Reduction",
	["Rejuv."] = "Rejuvenation",
}

--- Spells out the abbreviations in a label
---@param label string
---@return string
function PlainTerms.Expand(label)
	local color, text = label:match("^(%^x%x%x%x%x%x%x)(.*)$")
	text = text or label
	return (color or "")..(wholeLabels[text] or (text:gsub("%S+", words)))
end

-- Explanations for rows of the Calcs tab, looked up by the end of the spelled out label
local rowHelp = {
	{ "Total Increased", "Every \"increased\" bonus added together. 100% increased means double the base value." },
	{ "Total More", "\"More\" bonuses multiply each other and everything else, so they are worth more than the same amount of \"increased\"." },
	{ "DPS Multiplier", "How much of the damage gets through to the enemy set in Config. x 0.5 means half of it is resisted." },
	{ "Crit Effect Multiplier", "How much critical hits raise your average damage." },
	{ "Increased Crit Chance", "Bonuses to critical hit chance added together. They raise the base chance of the skill or weapon." },
	{ "Crit Chance", "How often a hit is a critical hit." },
	{ "Crit Multiplier", "How much damage a critical hit deals compared to a normal hit." },
	{ "Chance to Hit", "How often your attacks hit instead of missing." },
	{ "Accuracy", PlainTerms.stats.Accuracy },
	{ "Average Hit", PlainTerms.stats.AverageHit },
	{ "Average Damage", PlainTerms.stats.AverageDamage },
	{ "Added Minimum", "The smallest amount of damage added to each hit by gear, passives and buffs." },
	{ "Added Maximum", "The largest amount of damage added to each hit by gear, passives and buffs." },
	{ "Ailment Threshold", "The higher this is, the harder it is to apply ailments such as Shock and Chill." },
	{ "Stun Threshold", "The higher this is, the harder it is to be stunned." },
	{ "Global Base", "The base value that comes from passives, buffs and jewels instead of armour pieces." },
	{ "Unreserved", "What is left after skills that keep part of it set aside." },
	{ "Reserved", "The part set aside by skills that stay on." },
	{ "Stat Set", "Some skills have several parts with their own numbers, such as an arrow and the bolts it calls down." },
	{ "Active Skill", "Which skill of the group to look at." },
	{ "Effective Hit Pool", PlainTerms.stats.TotalEHP },
}

--- Explains a row of the Calcs tab, if there is something to explain
---@param label string @spelled out label
---@return string?
function PlainTerms.RowHelp(label)
	for _, entry in ipairs(rowHelp) do
		if label:sub(-#entry[1]) == entry[1] then
			return entry[2]
		end
	end
end

--- Splits a text into lines that fit a width
---@return string[]
function PlainTerms.Wrap(text, height, width)
	local lines = { }
	for _, line in ipairs(main:WrapString(text, height, width)) do
		table.insert(lines, line)
	end
	return lines
end

return PlainTerms
