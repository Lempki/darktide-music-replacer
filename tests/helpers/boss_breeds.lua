-- The game's boss breeds with their tags, as its breed files give them, by breed name.
-- The tags that do not matter for bosses, such as minion, are there too, so the specs see the real sets.

return {
	chaos_beast_of_nurgle = { monster = true, minion = true },
	chaos_plague_ogryn = { monster = true, minion = true },
	chaos_spawn = { monster = true, minion = true },
	chaos_ogryn_houndmaster = { melee = true, ogryn = true, monster = true, minion = true },
	chaos_daemonhost = { witch = true, monster = true, minion = true },
	chaos_daemonhost_torment = { witch = true, monster = true, minion = true },
	chaos_mutator_daemonhost = { witch = true, monster = true, minion = true, mutator = true },
	renegade_captain = { captain = true, minion = true },
	renegade_twin_captain = { captain = true, minion = true },
	renegade_twin_captain_two = { captain = true, minion = true },
	cultist_captain = { cultist_captain = true, minion = true },
	renegade_wizard = { psyker = true, lord = true, monster = true, minion = true },
}
