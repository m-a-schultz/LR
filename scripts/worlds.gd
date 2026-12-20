class_name Worlds
extends RefCounted
## Per-world palette and text, taken from the design doc.
## Placeholder art reads colours from here; real art replaces them.

static var _data: Array = []


static func get_world(i: int) -> Dictionary:
	if _data.is_empty():
		_build()
	return _data[clampi(i, 1, 6) - 1]


## The ship's briefing at the start of a level: what is worth taking here, in its own greedy voice.
static func briefing(w: int, l: int) -> String:
	var info := get_world(w)
	var n: String = String(info["special_name"])
	if info["kind"] == "extraction":
		return "This site has %s containing very valuable chemicals and minerals." % n
	if l % 2 == 1:
		return "This structure has %s that collectors will pay a high price for." % n
	return "This structure has %s that would be an excellent addition to our museum." % n


static func _c(hex: String) -> Color:
	return Color.html(hex)


static func _build() -> void:
	_data = [
		{
			"name": "Chime Meadow", "kind": "extraction",
			"mechanic": "Beam only. Mine chime-ore from the hills.",
			"bg": _c("#BFE3F2"), "dig": _c("#C98F5B"), "dig_line": _c("#8C6A4A"),
			"solid": _c("#6B4F37"), "solid_edge": _c("#2E2118"),
			"ladder": _c("#A9814F"), "accent": _c("#F2C14E"),
			"treasure": _c("#F2C14E"), "relic": _c("#E05CC2"), "cloth": _c("#E8DCC0"),
			"treasure_name": "chime-ore",
			"special_name": "a flawless chime-stone",
			"arrival": "Bright morning, chimes ringing.",
			"departure": "Same view. Hills hollowed out, chime posts silent.",
			"case_title": "Potosi silver mines, Spanish Empire",
			"case_tease": "Of course rayguns and interplanetary travel are fictional (for now), but a mountain of silver is not.",
			"case_outcome": "Legacy",
			"case_short": "In 1545 silver was found in a mountain at Potosi, high in the Andes. Spain forced thousands of Indigenous workers to dig it out, and the silver made the empire rich. Miners have worked that mountain for centuries.",
			"case_story": "Silver was found at Cerro Rico in 1545 (accounts differ on who first found it). From the 1570s the viceroy Francisco de Toledo organised the mita, a rotating system of forced labour adapted from an Inca practice. Men of working age from many provinces were sent to the mines and mills for a year at a time. Historians link the system to the deaths of many Indigenous miners. Cerro Rico produced most of the silver of the central Andes in this period. There is nothing here to give back: the silver was spent long ago.",
			"case_links": [["Cerro Rico (Wikipedia)", "https://en.wikipedia.org/wiki/Cerro_Rico"], ["Potosi (Encyclopedia.com)", "https://www.encyclopedia.com/places/latin-america-and-caribbean/south-american-political-geography/potosi"], ["Labour in the Potosi mines, 1680-1812 (Cambridge)", "https://www.cambridge.org/core/journals/international-review-of-social-history/article/dynamics-of-continuity-and-change-shifts-in-labour-relations-in-the-potosi-mines-16801812/D71140DC3C8D3AB2D160B89264812FA0"]],
		},
		{
			"name": "Glowcaves", "kind": "extraction",
			"mechanic": "Alcoves: hide and guards lose track of you.",
			"bg": _c("#14172E"), "dig": _c("#5B4B8A"), "dig_line": _c("#2B3A67"),
			"solid": _c("#2B3A67"), "solid_edge": _c("#0A0C1C"),
			"ladder": _c("#4DE1D0"), "accent": _c("#E05CC2"),
			"treasure": _c("#7CFFB2"), "relic": _c("#E05CC2"), "cloth": _c("#8A95D6"),
			"treasure_name": "glow-crystals",
			"special_name": "a master glow-crystal",
			"arrival": "Dark cave mouth with a warm glow within.",
			"departure": "Caves dark and drained of glow. Only the ship's lights remain.",
			"case_title": "D'Arcy oil concession, Persia, 1901",
			"case_tease": "Of course glow-crystals are made up, but a deal to drill for a whole country's oil really was signed.",
			"case_outcome": "Legacy",
			"case_short": "In 1901 a British businessman, William Knox D'Arcy, signed an agreement with Persia's ruler to search for oil. It gave him the right to drill for 60 years. Oil was found in 1908, and the company that grew from it later became BP.",
			"case_story": "The concession let D'Arcy explore for, produce and export petroleum for 60 years. Persia was promised 20,000 pounds in cash, 20,000 pounds in shares and 16% of annual net profits, though how that profit would be worked out was left loose. Oil was struck at Masjed Soleyman in 1908, and the Anglo-Persian Oil Company was formed in 1909. This was a signed agreement, not a raid, which is what makes it a grey area: the terms favoured the company, and Persia's oil was run by a foreign company for decades.",
			"case_links": [["D'Arcy Concession (Wikipedia)", "https://en.wikipedia.org/wiki/D%27Arcy_Concession"], ["D'Arcy Concession (Encyclopaedia Iranica)", "https://www.iranicaonline.org/?p=2051"], ["The first oil field in the Middle East (AAPG)", "https://www.aapg.org/news-and-media/details/explorer/articleid/47495/the-first-oil-field-in-the-middle-east"]],
		},
		{
			"name": "Canopy Village", "kind": "looting",
			"mechanic": "Enthrall ray and alien-only doors.",
			"bg": _c("#1F4D3A"), "dig": _c("#C69C6D"), "dig_line": _c("#8A6238"),
			"solid": _c("#5B3F26"), "solid_edge": _c("#20140B"),
			"ladder": _c("#B07A4A"), "accent": _c("#F29E4C"),
			"treasure": _c("#F29E4C"), "relic": _c("#F7D794"), "cloth": _c("#E8644A"),
			"treasure_name": "ancestor carvings",
			"special_name": "a sacred ancestor mask",
			"arrival": "Golden-hour village, lanterns lit, young aliens playing.",
			"departure": "Lanterns out, carvings gone from the doorways, aliens gathered below.",
			"case_title": "Asante gold regalia, Kumasi 1874",
			"case_tease": "Of course nobody has a dig beam (yet), but gold carvings really were carried out of a royal palace.",
			"case_outcome": "Loaned",
			"case_short": "In 1874 British soldiers took many gold objects from the Asante king's palace in Kumasi, in what is now Ghana. Some ended up in London museums. In 2024 some were sent back to Kumasi, but only on loan.",
			"case_story": "On 4 February 1874 British troops looted the royal palace in Kumasi. Several hundred pieces were taken, and many were sold in London and spread among museums and collectors. In 2024 the British Museum and the V&A agreed to lend 32 pieces to the Manhyia Palace Museum in Kumasi for three years, with an option to extend. It is a loan rather than a return because both museums are barred from giving away objects in their collections. Separately, the Fowler Museum in Los Angeles transferred seven pieces to the Asante.",
			"case_links": [["A history of Asante gold at the V&A", "https://www.vam.ac.uk/articles/a-history-of-asante-gold-at-the-vanda"], ["British Museum and V&A loans to Ghana (The Art Newspaper)", "https://www.theartnewspaper.com/2024/01/25/british-museum-and-va-set-important-precedent-with-loans-to-ghana"], ["Fowler Museum repatriation (The Art Newspaper)", "https://www.theartnewspaper.com/2024/02/05/fowler-museum-los-angeles-asante-repatriation-ghana"]],
		},
		{
			"name": "Tide Terraces", "kind": "looting",
			"mechanic": "Tides flood the lower rows (not built yet).",
			"bg": _c("#1D4E89"), "dig": _c("#D9C28F"), "dig_line": _c("#A89060"),
			"solid": _c("#6C7A89"), "solid_edge": _c("#26303A"),
			"ladder": _c("#E9D8A6"), "accent": _c("#FF8A65"),
			"treasure": _c("#F4F1EC"), "relic": _c("#FF8A65"), "cloth": _c("#2A9D8F"),
			"treasure_name": "pearl-lanterns",
			"special_name": "a royal pearl-lantern",
			"arrival": "Terraced coast at low tide, boats at the quay.",
			"departure": "Quay empty, lantern poles dark, sand scarred by dig holes.",
			"case_title": "Moctezuma's feather headdress",
			"case_tease": "Of course the aliens are made up, but there is a real feathered headdress in a real museum, and two countries disagree about it.",
			"case_outcome": "Refused",
			"case_short": "A feathered headdress known as Moctezuma's has been in Austria for about 430 years. Mexico has asked to borrow it. Austria says it is too fragile to travel.",
			"case_story": "The headdress appears in a 1596 inventory of Ambras Castle in Austria and is now in the Weltmuseum Wien. In 2020 Mexico asked for a loan for the 500th anniversary of the fall of Tenochtitlan. Austria refused, saying transport risked damage and pointing to a 2010 to 2012 study. Mexico's side called the reason a pretext, and some experts dispute the assessment. Mexico has talked about a long-term loan rather than a permanent return.",
			"case_links": [["Contested patrimonio (Harvard DRCLAS)", "https://revista.drclas.harvard.edu/contested-patrimonio"], ["Why did the headdress end up in Vienna? (Discover)", "https://discovermagazine.com/the-sciences/why-did-the-aztec-empires-headdress-of-montezuma-end-up-in-vienna"], ["Austrian museum says it would be damaged (AP via Jakarta Post)", "https://www.thejakartapost.com/life/2020/10/15/aztec-headdress-would-be-damaged-in-journey-to-mexico-austrian-museum-says"]],
		},
		{
			"name": "Garden Palace", "kind": "looting",
			"mechanic": "No new guard type yet (weapons are shelved).",
			"bg": _c("#4A2C4F"), "dig": _c("#E0CFBC"), "dig_line": _c("#B49E86"),
			"solid": _c("#2A2630"), "solid_edge": _c("#0D0B10"),
			"ladder": _c("#C98B73"), "accent": _c("#1F7A83"),
			"treasure": _c("#F2D08A"), "relic": _c("#9CC7D6"), "cloth": _c("#E8B4A0"),
			"treasure_name": "palace art",
			"special_name": "a masterwork painting",
			"arrival": "Palace gardens in bloom at dusk, pools reflecting lit arcades.",
			"departure": "Gardens trampled, arcades stripped bare, a thin smoke on the horizon.",
			"case_title": "Yuanmingyuan (Old Summer Palace), Beijing, 1860",
			"case_tease": "Of course spaceships that hover over gardens are fiction, but this palace garden was real, and so was what happened to it.",
			"case_outcome": "Dispersed",
			"case_short": "In October 1860, during a war with China, British and French soldiers took treasures from the emperor's Old Summer Palace near Beijing. Then the British burned it. The objects were scattered across museums and collections in several countries.",
			"case_story": "The Yuanmingyuan was an imperial garden palace full of art. In October 1860, near the end of the Second Opium War, French and British troops looted it. On 18 and 19 October British forces burned most of it on Lord Elgin's orders, in retaliation for the mistreatment of captured delegates. Local people also took things in the chaos. The objects were scattered, and it is still argued where they belong.",
			"case_links": [["A destructive conclusion (MIT Visualizing Cultures)", "https://visualizingcultures.mit.edu/opium_wars_02/ow2_essay05.html"], ["Destruction, looting and memory (MIT Visualizing Cultures)", "https://visualizingcultures.mit.edu/garden_perfect_brightness_03/ymy303/index.htm"], ["Old Summer Palace (Wikipedia)", "https://en.wikipedia.org/wiki/Old_Summer_Palace"]],
		},
		{
			"name": "The Great Temple", "kind": "looting",
			"mechanic": "Alarm shrines ring when a treasure is lifted (not built yet).",
			"bg": _c("#2A1B3D"), "dig": _c("#C9A77C"), "dig_line": _c("#8E7249"),
			"solid": _c("#1B1426"), "solid_edge": _c("#E8B94A"),
			"ladder": _c("#E8B94A"), "accent": _c("#A63D40"),
			"treasure": _c("#E8B94A"), "relic": _c("#FF5E5B"), "cloth": _c("#A63D40"),
			"treasure_name": "shared heritage",
			"special_name": "the central heritage piece",
			"arrival": "The temple lit and full, aliens at the steps.",
			"departure": "Dim, scarred, empty. The last alien looks up at the ship.",
			"case_title": "Benin Bronzes, 1897",
			"case_tease": "Of course our ship is fictional, but these artworks are real, and you can walk past some of them in museums today.",
			"case_outcome": "Partial",
			"case_short": "In 1897 British soldiers attacked Benin City, in what is now Nigeria, and took thousands of artworks from the king's palace. They are now in museums around the world. In 2025 the Netherlands sent 119 of them back. The British Museum holds around 900.",
			"case_story": "British forces captured Benin City in 1897 and sent the king, Ovonramwen, into exile, and the palace was sacked. The objects were sold and spread to museums in Europe and North America. In June 2025 the Netherlands returned 119 of them to Nigeria, described as the largest single return tied to the 1897 expedition. The British Museum holds more than 900 Benin objects and has pointed to the British Museum Act 1963, which generally bars it from giving objects away.",
			"case_links": [["The Netherlands returns 119 sculptures (Al Jazeera)", "https://www.aljazeera.com/news/2025/6/21/the-netherlands-returns-119-stolen-sculptures-to-nigeria"], ["Netherlands to return Benin Bronzes (The Art Newspaper)", "https://theartnewspaper.com/2025/02/20/netherlands-return-benin-bronzes-nigeria"], ["British Museum under pressure (Reuters via Yahoo)", "https://www.yahoo.com/news/british-museum-under-pressure-netherlands-173612506.html"]],
		},
	]
