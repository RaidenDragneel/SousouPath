local ADDON, OFA = ...
-- Recommended paths, computed by tools/make_paths.py with the route builder: the zones a whole 1-60 route
-- really uses when it may pick any zone of the faction, in the order it reaches them. Do not edit by hand.
OFA.RecommendedPaths = {
  [1] = {
    A = { 12, 148, 331, 11, 38, 44, 406, 45, 267, 405, 33, 8, 15, 16591, 3, 47, 440, 357, 51, 16, 4, 490, 46, 618, 361, 616, 139, 28 },   -- Elwynn Forest, Darkshore, Ashenvale, Wetlands, Loch Modan, Redridge Mountains, Stonetalon Mountains, Arathi Highlands, Hillsbrad Foothills, Desolace, Stranglethorn Vale, Swamp of Sorrows, Dustwallow Marsh, Riverglades, Badlands, The Hinterlands, Tanaris, Feralas, Searing Gorge, Azshara, Blasted Lands, Un'Goro Crater, Burning Steppes, Winterspring, Felwood, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [2] = {
    H = { 14, 17, 406, 331, 267, 400, 45, 405, 33, 15, 8, 16591, 3, 440, 357, 47, 51, 490, 16, 618, 361, 616, 139, 28 },   -- Durotar, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Desolace, Stranglethorn Vale, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Searing Gorge, Un'Goro Crater, Azshara, Winterspring, Felwood, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [3] = {
    A = { 1, 148, 331, 406, 44, 11, 267, 45, 33, 10, 405, 16591, 3, 15, 440, 357, 47, 16, 51, 4, 490, 361, 618, 46, 1377, 616 },   -- Dun Morogh, Darkshore, Ashenvale, Stonetalon Mountains, Redridge Mountains, Wetlands, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Duskwood, Desolace, Riverglades, Badlands, Dustwallow Marsh, Tanaris, Feralas, The Hinterlands, Azshara, Searing Gorge, Blasted Lands, Un'Goro Crater, Felwood, Winterspring, Burning Steppes, Silithus, Mount Hyjal
  },
  [4] = {
    A = { 141, 148, 331, 406, 44, 11, 267, 45, 33, 10, 405, 16591, 3, 15, 440, 357, 47, 51, 16, 4, 490, 46, 361, 618, 1377, 616 },   -- Teldrassil, Darkshore, Ashenvale, Stonetalon Mountains, Redridge Mountains, Wetlands, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Duskwood, Desolace, Riverglades, Badlands, Dustwallow Marsh, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Blasted Lands, Un'Goro Crater, Burning Steppes, Felwood, Winterspring, Silithus, Mount Hyjal
  },
  [5] = {
    H = { 85, 17, 406, 331, 267, 400, 33, 45, 405, 15, 8, 16591, 3, 440, 357, 47, 51, 361, 16, 490, 618, 616, 28, 139, 1377 },   -- Tirisfal Glades, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Stranglethorn Vale, Arathi Highlands, Desolace, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Searing Gorge, Felwood, Azshara, Un'Goro Crater, Winterspring, Mount Hyjal, Western Plaguelands, Eastern Plaguelands, Silithus
  },
  [6] = {
    H = { 215, 17, 406, 331, 267, 400, 45, 405, 33, 15, 8, 16591, 440, 357, 47, 51, 361, 16, 490, 618, 616, 28, 139, 1377 },   -- Mulgore, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Desolace, Stranglethorn Vale, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Tanaris, Feralas, The Hinterlands, Searing Gorge, Felwood, Azshara, Un'Goro Crater, Winterspring, Mount Hyjal, Western Plaguelands, Eastern Plaguelands, Silithus
  },
  [7] = {
    A = { 1, 148, 331, 406, 44, 11, 267, 45, 33, 10, 405, 16591, 3, 15, 440, 357, 47, 16, 51, 4, 490, 361, 618, 46, 1377, 616 },   -- Dun Morogh, Darkshore, Ashenvale, Stonetalon Mountains, Redridge Mountains, Wetlands, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Duskwood, Desolace, Riverglades, Badlands, Dustwallow Marsh, Tanaris, Feralas, The Hinterlands, Azshara, Searing Gorge, Blasted Lands, Un'Goro Crater, Felwood, Winterspring, Burning Steppes, Silithus, Mount Hyjal
  },
  [8] = {
    H = { 14, 17, 406, 331, 267, 400, 45, 33, 405, 15, 8, 16591, 440, 357, 47, 51, 16, 361, 490, 618, 616, 139, 28 },   -- Durotar, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Desolace, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Felwood, Un'Goro Crater, Winterspring, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [95] = {
    A = { 16593, 148, 331, 44, 11, 38, 10, 267, 45, 405, 33, 15, 16591, 3, 440, 357, 47, 16, 51, 490, 361, 618, 616, 139, 28 },   -- Zephras Isle, Darkshore, Ashenvale, Redridge Mountains, Wetlands, Loch Modan, Duskwood, Hillsbrad Foothills, Arathi Highlands, Desolace, Stranglethorn Vale, Dustwallow Marsh, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Azshara, Searing Gorge, Un'Goro Crater, Felwood, Winterspring, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
    H = { 16593, 17, 406, 331, 267, 400, 45, 33, 405, 15, 8, 16591, 3, 440, 357, 47, 51, 16, 490, 618, 361, 28, 139, 616 },   -- Zephras Isle, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Desolace, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Un'Goro Crater, Winterspring, Felwood, Western Plaguelands, Eastern Plaguelands, Mount Hyjal
  },
}
