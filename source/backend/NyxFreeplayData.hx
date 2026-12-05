package backend;

import backend.WeekData;
import states.StoryMenuState;
import haxe.Json;

/**
 * A "mix" is another version of the same song (V-Slice style "Pico Mix").
 * It's declared in `data/<song>/mixes.json`, for example:
 *
 * {
 *   "mixes": [
 *     { "id": "pico", "name": "Pico Mix", "suffix": "-pico", "player": "pico-playable", "icon": "pico" }
 *   ]
 * }
 *
 * The chart of the mix is `data/<song>/<song><suffix>.json` (and `<song><suffix>-<difficulty>.json`),
 * so for `bopeebo` + `-pico` it would be `bopeebo-pico.json` / `bopeebo-pico-hard.json`.
 * If that chart has its own "song" field, its audio can live in another folder too.
 */
typedef NyxMix =
{
	var id:String;
	var name:String;
	var suffix:String;
	@:optional var player:String; // character forced for this mix (the player can still override it)
	@:optional var icon:String; // icon shown for this mix
}

/** A character that can be picked in the freeplay. */
class NyxPlayable
{
	public var name:String;
	public var icon:String;
	public var color:Int;

	public function new(name:String, icon:String, color:Int)
	{
		this.name = name;
		this.icon = icon;
		this.color = color;
	}
}

/** One row of the freeplay list: a song or a separator (week / mod). */
class NyxEntry
{
	public static inline var SONG:Int = 0;
	public static inline var WEEK:Int = 1;
	public static inline var MOD:Int = 2;

	public var kind:Int = SONG;
	public var label:String = '';
	public var songName:String = '';
	public var week:Int = 0; // index in WeekData.weeksList
	public var weekLabel:String = '';
	public var folder:String = ''; // mod folder ('' = base game)
	public var modLabel:String = '';
	public var icon:String = 'face';
	public var color:Int = 0xFF00E5FF;
	public var mixes:Array<NyxMix> = [];
	public var mixIndex:Int = 0; // 0 = original, 1... = mixes[mixIndex - 1]
	public var lastDifficulty:String = null;

	public function new() {}

	public var selectable(get, never):Bool;

	inline function get_selectable():Bool
		return kind == SONG;

	public function currentMix():NyxMix
		return (mixIndex > 0 && mixIndex <= mixes.length) ? mixes[mixIndex - 1] : null;

	/** Name used to find the chart files: `bopeebo` or `bopeebo-pico`. */
	public function chartName():String
	{
		var mix:NyxMix = currentMix();
		return Paths.formatToSongPath(songName) + (mix != null ? mix.suffix : '');
	}

	/** Key used to save the score (every mix has its own score). */
	public function scoreKey():String
		return chartName();

	public function iconName():String
	{
		var mix:NyxMix = currentMix();
		return (mix != null && mix.icon != null && mix.icon.length > 0) ? mix.icon : icon;
	}

	public function mixName():String
	{
		var mix:NyxMix = currentMix();
		return mix != null ? mix.name : 'ORIGINAL';
	}
}

class NyxFreeplayData
{
	public static inline var BASE_LABEL:String = 'BASE GAME';

	static var playableCache:Map<String, Array<NyxPlayable>> = [];

	/**
	 * Builds the list: base game first, then every mod, and inside each one a separator per week.
	 * If the base game has no weeks, the list just starts with the mods.
	 */
	public static function buildEntries():Array<NyxEntry>
	{
		playableCache.clear();
		WeekData.reloadWeekFiles(false);

		var entries:Array<NyxEntry> = [];

		// folders in order of appearance, base game ('') always first
		var folders:Array<String> = [];
		for (weekName in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(weekName);
			if (week == null) continue;
			var f:String = (week.folder != null) ? week.folder : '';
			if (!folders.contains(f)) folders.push(f);
		}
		if (folders.contains(''))
		{
			folders.remove('');
			folders.insert(0, '');
		}

		var lastMod:String = Mods.currentModDirectory;
		var showModHeaders:Bool = folders.length > 1 || (folders.length == 1 && folders[0] != '');

		for (folder in folders)
		{
			var modLabel:String = getModLabel(folder);
			var addedModHeader:Bool = false;

			for (i in 0...WeekData.weeksList.length)
			{
				var week:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
				if (week == null) continue;
				var weekFolder:String = (week.folder != null) ? week.folder : '';
				if (weekFolder != folder) continue;
				if (weekIsLocked(week)) continue;
				if (week.songs == null || week.songs.length < 1) continue;

				if (showModHeaders && !addedModHeader)
				{
					var header:NyxEntry = new NyxEntry();
					header.kind = NyxEntry.MOD;
					header.label = modLabel;
					header.folder = folder;
					header.modLabel = modLabel;
					entries.push(header);
					addedModHeader = true;
				}

				var weekLabel:String = (week.weekName != null && week.weekName.length > 0) ? week.weekName : WeekData.weeksList[i];

				var weekHeader:NyxEntry = new NyxEntry();
				weekHeader.kind = NyxEntry.WEEK;
				weekHeader.label = weekLabel;
				weekHeader.weekLabel = weekLabel;
				weekHeader.week = i;
				weekHeader.folder = folder;
				weekHeader.modLabel = modLabel;
				entries.push(weekHeader);

				Mods.currentModDirectory = folder;
				for (song in week.songs)
				{
					var colors:Array<Int> = song[2];
					if (colors == null || colors.length < 3) colors = [146, 113, 253];

					var entry:NyxEntry = new NyxEntry();
					entry.kind = NyxEntry.SONG;
					entry.songName = song[0];
					entry.label = song[0];
					entry.icon = song[1];
					entry.color = FlxColor.fromRGB(colors[0], colors[1], colors[2]);
					entry.week = i;
					entry.weekLabel = weekLabel;
					entry.folder = folder;
					entry.modLabel = modLabel;
					entry.mixes = loadMixes(song[0]);
					entries.push(entry);
				}
			}
		}

		Mods.currentModDirectory = lastMod;
		return entries;
	}

	static function weekIsLocked(week:WeekData):Bool
	{
		return (!week.startUnlocked
			&& week.weekBefore != null
			&& week.weekBefore.length > 0
			&& (!StoryMenuState.weekCompleted.exists(week.weekBefore) || !StoryMenuState.weekCompleted.get(week.weekBefore)));
	}

	public static function getModLabel(folder:String):String
	{
		if (folder == null || folder.length < 1) return BASE_LABEL;
		var name:String = folder;
		try
		{
			var pack:Dynamic = Mods.getPack(folder);
			if (pack != null && pack.name != null && Std.string(pack.name).length > 0) name = Std.string(pack.name);
		}
		catch (e:Dynamic) {}
		return name;
	}

	// ------------------------------------------------------------------------------------------
	// Mixes
	// ------------------------------------------------------------------------------------------

	/** Needs `Mods.currentModDirectory` to be the folder of the song. */
	static function loadMixes(songName:String):Array<NyxMix>
	{
		var out:Array<NyxMix> = [];
		var raw:String = null;
		try
		{
			raw = Paths.getTextFromFile('data/' + Paths.formatToSongPath(songName) + '/mixes.json');
		}
		catch (e:Dynamic) {}
		if (raw == null || raw.length < 2) return out;

		try
		{
			var data:Dynamic = Json.parse(raw);
			var list:Array<Dynamic> = Std.isOfType(data, Array) ? data : (data.mixes != null ? data.mixes : []);
			for (m in list)
			{
				if (m == null || m.suffix == null) continue;

				var suffix:String = Std.string(m.suffix);
				if (!suffix.startsWith('-')) suffix = '-' + suffix;

				var mix:NyxMix = {
					id: (m.id != null) ? Std.string(m.id) : suffix.substr(1),
					name: (m.name != null) ? Std.string(m.name) : suffix.substr(1).toUpperCase(),
					suffix: suffix,
					player: (m.player != null) ? Std.string(m.player) : null,
					icon: (m.icon != null) ? Std.string(m.icon) : null
				};
				out.push(mix);
			}
		}
		catch (e:Dynamic)
		{
			trace('Error reading mixes.json of "$songName": $e');
		}
		return out;
	}

	// ------------------------------------------------------------------------------------------
	// Playable characters
	// ------------------------------------------------------------------------------------------

	/**
	 * Characters the player can use in a song of `modFolder`: the base game ones, the global mods,
	 * the main `mods/characters` folder and the folder of that mod.
	 *
	 * A character is playable if its json has `"playable": true`, or `"_editor_isPlayer": true`
	 * (what the Character Editor saves when it's made as a player), or if it's `bf`.
	 * `"playable": false` hides it. Game over / holding variants are ignored unless they say `"playable": true`.
	 */
	public static function getPlayable(modFolder:String):Array<NyxPlayable>
	{
		if (modFolder == null) modFolder = '';
		if (playableCache.exists(modFolder)) return playableCache.get(modFolder);

		var out:Array<NyxPlayable> = [];

		#if MODS_ALLOWED
		var lastMod:String = Mods.currentModDirectory;
		Mods.currentModDirectory = modFolder;

		var names:Array<String> = [];
		var dirs:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (dir in dirs)
		{
			if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) continue;
			for (file in FileSystem.readDirectory(dir))
			{
				if (!file.toLowerCase().endsWith('.json')) continue;

				var name:String = file.substr(0, file.length - 5);
				if (names.contains(name)) continue;
				names.push(name);

				var info:NyxPlayable = readPlayable(haxe.io.Path.join([dir, file]), name);
				if (info != null) out.push(info);
			}
		}

		Mods.currentModDirectory = lastMod;
		#end

		// bf must always exist
		var hasBf:Bool = false;
		for (c in out)
			if (c.name == 'bf') hasBf = true;
		if (!hasBf) out.insert(0, new NyxPlayable('bf', 'bf', 0xFF31B0D1));

		out.sort(function(a:NyxPlayable, b:NyxPlayable)
		{
			if (a.name == 'bf') return -1;
			if (b.name == 'bf') return 1;
			return (a.name.toLowerCase() < b.name.toLowerCase()) ? -1 : 1;
		});

		playableCache.set(modFolder, out);
		return out;
	}

	public static function isPlayable(name:String, modFolder:String):Bool
	{
		if (name == null) return false;
		for (c in getPlayable(modFolder))
			if (c.name == name) return true;
		return false;
	}

	public static function findPlayable(name:String, modFolder:String):NyxPlayable
	{
		if (name == null) return null;
		for (c in getPlayable(modFolder))
			if (c.name == name) return c;
		return null;
	}

	#if MODS_ALLOWED
	static function readPlayable(path:String, name:String):NyxPlayable
	{
		try
		{
			var json:Dynamic = Json.parse(File.getContent(path));

			var explicit:Bool = Reflect.hasField(json, 'playable');
			var playable:Bool = explicit ? (json.playable == true) : (json._editor_isPlayer == true);
			if (name == 'bf' && !explicit) playable = true;
			if (!playable) return null;

			if (!explicit)
			{
				var lower:String = name.toLowerCase();
				if (lower.contains('dead') || lower.contains('death') || lower.contains('holding')) return null;
			}

			var icon:String = (json.healthicon != null && Std.string(json.healthicon).length > 0) ? Std.string(json.healthicon) : name;
			var color:Int = 0xFF00E5FF;
			var c:Array<Int> = json.healthbar_colors;
			if (c != null && c.length > 2) color = FlxColor.fromRGB(c[0], c[1], c[2]);

			return new NyxPlayable(name, icon, color);
		}
		catch (e:Dynamic) {}
		return null;
	}
	#end
}
