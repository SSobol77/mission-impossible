# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Prints the M7-10 credit curve: cumulative first-completion income per act at several star shares
## against the price of every upgrade (EconomyCurve), plus the break-even star share.
## Usage: godot --headless --path . -s tools/economy_report.gd
extends SceneTree


func _initialize() -> void:
	var campaign: CampaignDef = load("res://content/campaign/blue_campaign.tres")
	var economy: EconomyDef = load("res://content/campaign/economy.tres")
	var frames: PackedStringArray = EconomyCurve.airframes(campaign)
	var cost: int = EconomyCurve.total_upgrade_cost(economy, frames.size())
	print("economy_report: %d airframes (%s), all upgrades %d credits" % [frames.size(), ", ".join(frames), cost])
	print(
		(
			"economy_report: kills at %d %% of Red units, first completions only"
			% roundi(economy.expected_kill_fraction * 100)
		)
	)
	for act: int in range(1, 5):
		var terms: Array[Vector3] = EconomyCurve.mission_terms(campaign, act)
		var line: String = "economy_report: end of act %d (%2d missions):" % [act, terms.size()]
		for share: float in [0.5, 0.67, 0.7, 0.85, 1.0]:
			line += (
				"  %d%%=%5.0f"
				% [roundi(share * 100), EconomyCurve.income_of(terms, share, economy.expected_kill_fraction)]
			)
		print(line)
	print(
		(
			"economy_report: break-even star share %.2f (target %.2f)"
			% [EconomyCurve.break_even_star_fraction(campaign, economy), economy.target_star_fraction]
		)
	)
	quit()
