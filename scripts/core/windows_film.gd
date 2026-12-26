class_name WindowsFilm
extends RefCounted
## Sous Windows, tire d'une vidéo ses images et son son avec les outils du
## système : Godot ne lit que l'Ogg Theora, et il n'y a rien à télécharger. Sert
## aussi aux sons que Godot ne lit pas (m4a, flac, wma…).
##
## Le script est constant et n'a pas de guillemets doubles. Le fichier choisi lui
## parvient par une variable d'environnement : son nom ne peut rien exécuter.

const SCRIPT := """
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Storage.StorageFolder, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Storage.CreationCollisionOption, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Media.Editing.MediaClip, Windows.Media.Editing, ContentType = WindowsRuntime]
$null = [Windows.Media.Editing.MediaComposition, Windows.Media.Editing, ContentType = WindowsRuntime]
$null = [Windows.Media.Editing.VideoFramePrecision, Windows.Media.Editing, ContentType = WindowsRuntime]
$null = [Windows.Media.Transcoding.MediaTranscoder, Windows.Media.Transcoding, ContentType = WindowsRuntime]
$null = [Windows.Media.Transcoding.PrepareTranscodeResult, Windows.Media.Transcoding, ContentType = WindowsRuntime]
$null = [Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media.MediaProperties, ContentType = WindowsRuntime]
$null = [Windows.Media.MediaProperties.AudioEncodingQuality, Windows.Media.MediaProperties, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.ImageStream, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
$tools = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
$get = $tools | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$do = $tools | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress`1' } | Select-Object -First 1
function Wait-For($job, [Type]$kind) { $task = $get.MakeGenericMethod($kind).Invoke($null, @($job)); $task.Wait(); $task.Result }
$out = $env:HORS_PISTE_OUT
$rate = [double]::Parse($env:HORS_PISTE_RATE, [Globalization.CultureInfo]::InvariantCulture)
$longest = [double]::Parse($env:HORS_PISTE_LONGEST, [Globalization.CultureInfo]::InvariantCulture)
$file = Wait-For ([Windows.Storage.StorageFile]::GetFileFromPathAsync($env:HORS_PISTE_SOURCE)) ([Windows.Storage.StorageFile])
$count = 0
try {
	$clip = Wait-For ([Windows.Media.Editing.MediaClip]::CreateFromFileAsync($file)) ([Windows.Media.Editing.MediaClip])
	$film = New-Object Windows.Media.Editing.MediaComposition
	$add = [System.Collections.Generic.ICollection[Windows.Media.Editing.MediaClip]].GetMethod('Add')
	$add.Invoke($film.Clips, @($clip)) | Out-Null
	$last = [Math]::Min($clip.OriginalDuration.TotalSeconds, $longest)
	$shape = $clip.GetVideoEncodingProperties()
	$zoom = [Math]::Min(1.0, [double]$env:HORS_PISTE_WIDE / [Math]::Max($shape.Width, $shape.Height))
	$wide = [int][Math]::Max(2, [Math]::Round($shape.Width * $zoom))
	$high = [int][Math]::Max(2, [Math]::Round($shape.Height * $zoom))
	$times = New-Object 'System.Collections.Generic.List[TimeSpan]'
	for ($i = 0; $i -lt [Math]::Max(1, [Math]::Floor($last * $rate)); $i++) { $times.Add([TimeSpan]::FromSeconds($i / $rate)) }
	$many = [System.Collections.Generic.IReadOnlyList[Windows.Graphics.Imaging.ImageStream]]
	$views = Wait-For ($film.GetThumbnailsAsync($times, $wide, $high, [Windows.Media.Editing.VideoFramePrecision]::NearestFrame)) $many
	foreach ($view in $views) {
		$from = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($view)
		$to = [IO.File]::Create((Join-Path $out ('{0:d4}.jpg' -f $count)))
		$from.CopyTo($to)
		$to.Dispose()
		$from.Dispose()
		$count++
	}
} catch { }
$sound = 0
try {
	$folder = Wait-For ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync($out)) ([Windows.Storage.StorageFolder])
	$voice = Wait-For ($folder.CreateFileAsync('son.mp3', [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])
	$coder = New-Object Windows.Media.Transcoding.MediaTranscoder
	$coder.TrimStopTime = [TimeSpan]::FromSeconds($longest)
	$form = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp3([Windows.Media.MediaProperties.AudioEncodingQuality]::Medium)
	$ready = Wait-For ($coder.PrepareFileTranscodeAsync($file, $voice, $form)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
	if ($ready.CanTranscode) {
		$do.MakeGenericMethod([double]).Invoke($null, @($ready.TranscodeAsync())).Wait()
		$sound = 1
	}
} catch { }
if ($count + $sound -eq 0) { exit 3 }
exit 0
"""


static func possible() -> bool:
	return OS.has_feature("windows")


## Bloque jusqu'à la fin : à lancer hors du fil principal. Renvoie les images et le
## son (mp3) trouvés, tous deux vides si Windows ne sait pas lire ce fichier.
static func convert(path: String, rate: float, longest: float, wide: int) -> Dictionary:
	var out := OS.get_temp_dir().path_join("hors-piste-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		return {"frames": [], "sound": PackedByteArray()}
	OS.set_environment("HORS_PISTE_SOURCE", path.replace("/", "\\"))
	OS.set_environment("HORS_PISTE_OUT", out.replace("/", "\\"))
	OS.set_environment("HORS_PISTE_RATE", str(rate))
	OS.set_environment("HORS_PISTE_LONGEST", str(longest))
	OS.set_environment("HORS_PISTE_WIDE", str(wide))
	OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", SCRIPT])
	var frames: Array[PackedByteArray] = []
	while FileAccess.file_exists(out.path_join("%04d.jpg" % frames.size())):
		frames.append(FileAccess.get_file_as_bytes(out.path_join("%04d.jpg" % frames.size())))
	var sound := FileAccess.get_file_as_bytes(out.path_join("son.mp3")) if FileAccess.file_exists(out.path_join("son.mp3")) else PackedByteArray()
	for name in DirAccess.get_files_at(out):
		DirAccess.remove_absolute(out.path_join(name))
	DirAccess.remove_absolute(out)
	return {"frames": frames, "sound": sound}
