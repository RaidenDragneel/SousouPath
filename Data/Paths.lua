local ADDON, OFA = ...
-- Recommended paths, computed by tools/make_paths.py with the route builder: the zones a whole 1-60 route
-- really uses when it may pick any zone of the faction, in the order it reaches them. Do not edit by hand.
OFA.RecommendedPaths = {
  [1] = {
    A = { 12, 148, 331, 11, 38, 44, 10, 267, 405, 33, 8, 16591, 3, 440, 357, 15, 47, 16, 51, 4, 490, 46, 618, 361, 616, 139, 28 },   -- Elwynn Forest, Darkshore, Ashenvale, Wetlands, Loch Modan, Redridge Mountains, Duskwood, Hillsbrad Foothills, Desolace, Stranglethorn Vale, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, Dustwallow Marsh, The Hinterlands, Azshara, Searing Gorge, Blasted Lands, Un'Goro Crater, Burning Steppes, Winterspring, Felwood, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [2] = {
    H = { 14, 17, 406, 331, 267, 400, 45, 33, 405, 15, 8, 16591, 3, 440, 357, 47, 51, 16, 361, 490, 618, 616, 28, 139, 1377 },   -- Durotar, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Desolace, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Felwood, Un'Goro Crater, Winterspring, Mount Hyjal, Western Plaguelands, Eastern Plaguelands, Silithus
  },
  [3] = {
    A = { 1, 148, 331, 406, 44, 11, 267, 45, 33, 10, 8, 405, 16591, 3, 15, 440, 357, 47, 51, 4, 16, 490, 361, 618, 46, 616, 139, 28 },   -- Dun Morogh, Darkshore, Ashenvale, Stonetalon Mountains, Redridge Mountains, Wetlands, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Duskwood, Swamp of Sorrows, Desolace, Riverglades, Badlands, Dustwallow Marsh, Tanaris, Feralas, The Hinterlands, Searing Gorge, Blasted Lands, Azshara, Un'Goro Crater, Felwood, Winterspring, Burning Steppes, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [4] = {
    A = { 141, 148, 331, 406, 44, 11, 267, 45, 33, 10, 405, 16591, 3, 15, 440, 357, 47, 51, 16, 490, 618, 361, 46, 616, 139, 28 },   -- Teldrassil, Darkshore, Ashenvale, Stonetalon Mountains, Redridge Mountains, Wetlands, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Duskwood, Desolace, Riverglades, Badlands, Dustwallow Marsh, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Un'Goro Crater, Winterspring, Felwood, Burning Steppes, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [5] = {
    H = { 85, 17, 406, 331, 267, 400, 45, 33, 15, 405, 8, 16591, 3, 440, 357, 47, 51, 16, 490, 618, 361, 616, 139, 28, 1377 },   -- Tirisfal Glades, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Dustwallow Marsh, Desolace, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Un'Goro Crater, Winterspring, Felwood, Mount Hyjal, Eastern Plaguelands, Western Plaguelands, Silithus
  },
  [6] = {
    H = { 215, 17, 406, 331, 267, 400, 45, 33, 15, 405, 8, 16591, 440, 357, 47, 51, 16, 361, 490, 618, 616, 139, 28, 1377 },   -- Mulgore, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Dustwallow Marsh, Desolace, Swamp of Sorrows, Riverglades, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Felwood, Un'Goro Crater, Winterspring, Mount Hyjal, Eastern Plaguelands, Western Plaguelands, Silithus
  },
  [7] = {
    A = { 1, 148, 331, 406, 44, 11, 267, 45, 33, 10, 8, 405, 16591, 3, 15, 440, 357, 47, 51, 4, 16, 490, 361, 618, 46, 616, 139, 28 },   -- Dun Morogh, Darkshore, Ashenvale, Stonetalon Mountains, Redridge Mountains, Wetlands, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Duskwood, Swamp of Sorrows, Desolace, Riverglades, Badlands, Dustwallow Marsh, Tanaris, Feralas, The Hinterlands, Searing Gorge, Blasted Lands, Azshara, Un'Goro Crater, Felwood, Winterspring, Burning Steppes, Mount Hyjal, Eastern Plaguelands, Western Plaguelands
  },
  [8] = {
    H = { 14, 17, 406, 331, 267, 400, 45, 33, 405, 15, 8, 16591, 3, 440, 357, 47, 51, 16, 361, 490, 618, 616, 139, 28, 1377 },   -- Durotar, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Desolace, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Badlands, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Felwood, Un'Goro Crater, Winterspring, Mount Hyjal, Eastern Plaguelands, Western Plaguelands, Silithus
  },
  [95] = {
    A = { 16593, 148, 331, 44, 11, 10, 267, 45, 33, 15, 16591, 440, 357, 51, 47, 16, 490, 361, 618, 616, 1377 },   -- Zephras Isle, Darkshore, Ashenvale, Redridge Mountains, Wetlands, Duskwood, Hillsbrad Foothills, Arathi Highlands, Stranglethorn Vale, Dustwallow Marsh, Riverglades, Tanaris, Feralas, Searing Gorge, The Hinterlands, Azshara, Un'Goro Crater, Felwood, Winterspring, Mount Hyjal, Silithus
    H = { 16593, 17, 406, 331, 267, 400, 45, 33, 405, 15, 8, 16591, 440, 357, 47, 51, 16, 28, 490, 618, 616, 139 },   -- Zephras Isle, The Barrens, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Arathi Highlands, Stranglethorn Vale, Desolace, Dustwallow Marsh, Swamp of Sorrows, Riverglades, Tanaris, Feralas, The Hinterlands, Searing Gorge, Azshara, Western Plaguelands, Un'Goro Crater, Winterspring, Mount Hyjal, Eastern Plaguelands
  },
}
