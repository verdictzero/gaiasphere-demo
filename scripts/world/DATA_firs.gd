# WRITTEN BY tools/build_fir.py, with the firs themselves: not to be changed by hand.
# (The firs are described there, each a row of numbers; this is what the game
# needs of them.)

## The trees proper, small to giant, four to a size: what a wood is made of,
## what is felled and walked into (SCRIPT_flora.gd's "trees"). And each one's
## trunk at the ground, its radius in metres.
const TREES := ["fir_small_a", "fir_small_b", "fir_small_c", "fir_small_d", "fir_medium_a", "fir_medium_b", "fir_medium_c", "fir_medium_d", "fir_tall_a", "fir_tall_b", "fir_tall_c", "fir_tall_d", "fir_giant_a", "fir_giant_b", "fir_giant_c", "fir_giant_d"]
const TREE_TRUNKS := [0.13, 0.17, 0.14, 0.21, 0.26, 0.3, 0.27, 0.32, 0.42, 0.46, 0.5, 0.4, 0.62, 0.7, 0.72, 0.66]
## The young wood under and about them: four saplings, four young trees.
const YOUNG := ["fir_sapling_a", "fir_sapling_b", "fir_sapling_c", "fir_sapling_d", "fir_young_a", "fir_young_b", "fir_young_c", "fir_young_d"]
const YOUNG_TRUNKS := [0.012, 0.018, 0.024, 0.034, 0.05, 0.06, 0.075, 0.095]
## How many meshes each has, nearest first (<fir>_lod0.gltf and on).
const LEVELS := {"fir_sapling_a": 2, "fir_sapling_b": 2, "fir_sapling_c": 2, "fir_sapling_d": 2, "fir_young_a": 3, "fir_young_b": 3, "fir_young_c": 3, "fir_young_d": 3, "fir_small_a": 4, "fir_small_b": 4, "fir_small_c": 4, "fir_small_d": 4, "fir_medium_a": 4, "fir_medium_b": 4, "fir_medium_c": 4, "fir_medium_d": 4, "fir_tall_a": 4, "fir_tall_b": 4, "fir_tall_c": 4, "fir_tall_d": 4, "fir_giant_a": 4, "fir_giant_b": 4, "fir_giant_c": 4, "fir_giant_d": 4}
## How tall each stands, metres.
const HEIGHTS := {"fir_sapling_a": 1.2, "fir_sapling_b": 1.8, "fir_sapling_c": 2.5, "fir_sapling_d": 3.2, "fir_young_a": 4.5, "fir_young_b": 5.6, "fir_young_c": 6.6, "fir_young_d": 8, "fir_small_a": 11, "fir_small_b": 14, "fir_small_c": 12.5, "fir_small_d": 15, "fir_medium_a": 20, "fir_medium_b": 23, "fir_medium_c": 19, "fir_medium_d": 24.5, "fir_tall_a": 30, "fir_tall_b": 33, "fir_tall_c": 28.5, "fir_tall_d": 35, "fir_giant_a": 40, "fir_giant_b": 44, "fir_giant_c": 38, "fir_giant_d": 47}

## THE FAR CARDS. Every fir a long way off is one card with its picture on it,
## and the pictures are all on one sheet (assets/fir/textures/impostors/
## fir_cards_basecolor.png, baked by tools/bake_tree_impostors.gd): its size
## in pixels, and for each fir where its picture is on it (x, y, width, height)
## and the card's outline: five rows up the tree, each its height and half
## its width there, metres (the picture is the rectangle round them).
const CARD_SHEET := Vector2(4096, 3520)
const CARDS := {
	"fir_sapling_a": {"rect": [1416, 2956, 96, 144], "rows": [-0.1441, 0.1014, 0.0453, 0.1014, 0.1401, 0.4833, 0.3295, 0.5069, 1.3714, 0.1926]},
	"fir_sapling_b": {"rect": [3904, 2840, 144, 212], "rows": [-0.2161, 0.2035, 0.2036, 0.7631, 0.7631, 0.7479, 1.4625, 0.3714, 2.0221, 0.2849]},
	"fir_sapling_c": {"rect": [3904, 2524, 160, 292], "rows": [-0.3019, 0.1511, 0.2757, 0.1511, 0.4682, 0.8395, 1.4308, 0.7723, 2.7784, 0.291]},
	"fir_sapling_d": {"rect": [320, 2744, 228, 368], "rows": [-0.3843, 0.2334, -0.1396, 0.1529, 0.105, 1.1426, 0.5943, 1.207, 3.5298, 0.3782]},
	"fir_young_a": {"rect": [1072, 2956, 320, 452], "rows": [-0.5401, 0.9392, 0.1416, 1.93, 1.1642, 1.6083, 1.5051, 1.93, 4.9137, 0.5919]},
	"fir_young_b": {"rect": [12, 2744, 284, 512], "rows": [-0.6283, 0.2839, -0.2111, 0.2716, 0.2061, 1.7036, 1.4578, 1.8394, 6.047, 0.7407]},
	"fir_young_c": {"rect": [3040, 2700, 356, 568], "rows": [-0.7128, 0.3121, 0.2643, 0.2956, 0.7528, 2.3979, 3.6838, 2.4636, 7.1034, 0.7391]},
	"fir_young_d": {"rect": [2204, 2684, 452, 632], "rows": [-0.8094, 1.4429, -0.2253, 3.269, 0.9429, 3.3367, 4.4474, 2.5251, 8.5361, 0.5636]},
	"fir_small_a": {"rect": [3432, 2524, 448, 740], "rows": [-0.7804, 0.1493, -0.0186, 2.8376, 3.0288, 3.6838, 8.3617, 2.1406, 11.4091, 0.6721]},
	"fir_small_b": {"rect": [1716, 2092, 464, 848], "rows": [-0.7805, 0.3355, 2.0714, 4.0535, 3.9727, 4.1653, 10.6271, 2.488, 14.4297, 0.5871]},
	"fir_small_c": {"rect": [2680, 2700, 336, 792], "rows": [-0.7805, 0.2549, 1.7876, 2.7845, 3.4996, 2.9021, 9.4918, 2.157, 12.9159, 0.8236]},
	"fir_small_d": {"rect": [3432, 1580, 616, 920], "rows": [-1.4966, 4.5776, 0.6203, 5.6839, 3.7956, 5.0735, 10.1462, 3.2043, 15.4384, 0.5722]},
	"fir_medium_a": {"rect": [576, 1964, 472, 1044], "rows": [-0.7809, 0.4854, 4.534, 4.7243, 8.5201, 4.789, 17.821, 1.9415, 20.4784, 0.5177]},
	"fir_medium_b": {"rect": [1252, 1796, 440, 1136], "rows": [-0.7805, 0.669, 3.7721, 0.7646, 5.2897, 4.6514, 11.3598, 4.7151, 23.5, 0.9558]},
	"fir_medium_c": {"rect": [12, 1708, 540, 1012], "rows": [-0.7967, 0.5788, 1.7367, 1.0852, 4.2702, 5.1727, 10.6038, 5.3898, 19.4709, 2.1342]},
	"fir_medium_d": {"rect": [2920, 1496, 488, 1180], "rows": [-0.7808, 0.7079, 2.4431, 0.5309, 5.667, 5.3095, 10.5028, 5.1679, 25.0103, 2.1946]},
	"fir_tall_a": {"rect": [2368, 1328, 528, 1332], "rows": [-0.7812, 0.8656, 5.0911, 1.0717, 9.006, 6.1827, 14.8783, 6.1003, 30.5377, 1.319]},
	"fir_tall_b": {"rect": [3044, 12, 500, 1460], "rows": [-0.7811, 0.9016, 7.7986, 0.9016, 12.0884, 5.135, 16.3783, 5.8798, 33.5377, 1.7639]},
	"fir_tall_c": {"rect": [2368, 12, 652, 1292], "rows": [-0.7816, 1.0023, 4.8078, 7.0661, 8.5341, 7.5172, 15.9867, 5.8634, 29.0287, 0.8519]},
	"fir_tall_d": {"rect": [3568, 12, 416, 1544], "rows": [-0.7812, 1.0352, 12.8384, 1.0352, 17.3782, 4.8527, 24.188, 4.5939, 35.5377, 1.0676]},
	"fir_giant_a": {"rect": [1252, 12, 576, 1760], "rows": [-0.7821, 1.4385, 9.5478, 0.8091, 14.7128, 6.2033, 22.4603, 6.7428, 40.5377, 1.4385]},
	"fir_giant_b": {"rect": [676, 12, 552, 1928], "rows": [-0.7821, 1.376, 16.2128, 1.806, 19.0453, 5.2029, 24.7103, 6.4499, 44.5377, 2.064]},
	"fir_giant_c": {"rect": [12, 12, 640, 1672], "rows": [-0.7821, 1.3037, 6.589, 1.1532, 11.5031, 6.5684, 16.4172, 7.5211, 38.5306, 0.9527]},
	"fir_giant_d": {"rect": [1852, 12, 492, 2056], "rows": [-0.7817, 1.2706, 14.3181, 1.3862, 20.358, 5.7757, 32.4379, 5.2751, 47.5377, 2.1177]},
}
