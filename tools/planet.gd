extends SceneTree
## Dessine assets/planete.png, le motif damassé de la planète du ciel :
##   godot --headless --path . --script res://tools/planet.gd
## Les courbes de niveau d'un relief tordu, comme l'acier plié puis attaqué à
## l'acide. L'image fait le tour de la sphère : longitude en largeur, latitude en
## hauteur. En gris, le shader la colore (Planet).

const WIDTH := 2048
const HEIGHT := 1024


func _initialize() -> void:
	var folds := _noise(0.8, 11, 2)
	var twist := _noise(1.4, 23, 2)
	var grain := _noise(40.0, 37, 2)
	var picture := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_L8)
	for y in HEIGHT:
		var tilt := (0.5 - (y + 0.5) / HEIGHT) * PI
		for x in WIDTH:
			var turn := (x + 0.5) / WIDTH * TAU
			var p := Vector3(cos(tilt) * cos(turn), sin(tilt), cos(tilt) * sin(turn))
			var bent := p + 0.36 * Vector3(twist.get_noise_3dv(p), twist.get_noise_3dv(p + Vector3.ONE * 7.0), twist.get_noise_3dv(p - Vector3.ONE * 9.0))
			var high := folds.get_noise_3dv(bent) + 1.5 * bent.y
			# De larges couches d'acier, chacune striée de fines lignes.
			var layer := 0.5 + 0.5 * sin(high * 30.0)
			var line := 0.5 + 0.5 * sin(high * 118.0 + 1.5 * grain.get_noise_3dv(p))
			var shade := lerpf(0.16, 0.78, smoothstep(0.25, 0.75, layer)) + (line - 0.5) * 0.42 + 0.06 * grain.get_noise_3dv(p * 2.0)
			picture.set_pixel(x, y, Color(shade, shade, shade))
	picture.save_png("res://assets/planete.png")
	print("assets/planete.png : ", WIDTH, " x ", HEIGHT)
	quit()


func _noise(frequency: float, seed_value: int, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.seed = seed_value
	noise.fractal_octaves = octaves
	return noise
