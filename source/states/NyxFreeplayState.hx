package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;
import backend.NyxFreeplayData;
import backend.NyxFreeplayData.NyxEntry;
import backend.NyxFreeplayData.NyxPlayable;

import objects.Character;
import objects.HealthIcon;
import objects.NyxCapsule;
import objects.NyxTheme;

import options.GameplayChangersSubstate;
import substates.ResetScoreSubState;
import substates.NyxCharSelectSubState;

import flixel.group.FlxGroup;
import flixel.util.FlxGradient;
import flixel.util.FlxSpriteUtil;

import openfl.geom.Rectangle;
import openfl.utils.Assets;

/** A touch area (rectangle + callback). */
typedef NyxHit =
{
	var x:Float;
	var y:Float;
	var w:Float;
	var h:Float;
	var cb:Void->Void;
	@:optional var enabled:Void->Bool;
}

/**
 * Futuristic freeplay (inspired by the V-Slice one):
 *  - touch first: tap, swipe the list, tap the arrows. Keyboard / controller work too
 *  - separators for every mod and every week
 *  - song "mixes" (data/<song>/mixes.json), see backend/NyxFreeplayData.hx
 *  - pick the playable character (any character of the game or the mods that is playable)
 *
 * If the base game has no weeks it simply starts with the mods. Works with widescreen.
 */
class NyxFreeplayState extends MusicBeatState
{
	// persisted between visits
	static var curSelected:Int = -1;
	static var lastDifficultyName:String = null;
	static var prefsLoaded:Bool = false;
	/** null = use the character of the chart. */
	public static var chosenCharacter:String = null;

	var entries:Array<NyxEntry> = [];
	var entryY:Array<Float> = [];
	var pool:Array<NyxCapsule> = [];
	var hits:Array<NyxHit> = [];

	var curDifficulty:Int = 0;

	// layout
	var topH:Float = 56;
	var botH:Float = 46;
	var leftW:Float;
	var rightW:Float;
	var listX:Float;
	var capW:Int;
	var capH:Int = 64;
	var centerY:Float;
	var notch:Float = 0;
	var floorY:Float;
	var charCenterX:Float;

	// scrolling
	var scrollY:Float = 0;
	var targetY:Float = 0;
	var firstVisible:Int = 0;

	// touch
	var tDown:Bool = false;
	var tDrag:Bool = false;
	var tOnList:Bool = false;
	var tStartX:Float = 0;
	var tStartY:Float = 0;
	var tLastY:Float = 0;
	var tVel:Float = 0;
	var holdTime:Float = 0;

	// look
	var time:Float = 0;
	var accent:FlxColor = NyxTheme.CYAN;
	var accentTarget:FlxColor = NyxTheme.CYAN;
	var grid:FlxSprite;
	var glowL:FlxSprite;
	var glowR:FlxSprite;
	var topLine:FlxSprite;
	var platform:FlxSprite;
	var ring:FlxSprite;
	var tintables:Array<FlxSprite> = [];

	// left panel
	var charLayer:FlxGroup;
	var charSprite:Character = null;
	var shownCharName:String = null;
	var danceTimer:Float = 0;
	var diffText:FlxText;
	var diffArrowL:FlxText;
	var diffArrowR:FlxText;
	var mixBox:FlxSprite;
	var mixText:FlxText;
	var mixArrowL:FlxText;
	var mixArrowR:FlxText;
	var charBtnIcon:HealthIcon;
	var charBtnName:FlxText;
	var chartWarn:FlxText;

	// right panel
	var scoreDigits:Array<FlxText> = [];
	var clearedText:FlxText;
	var cardIcon:HealthIcon;
	var cardTitle:FlxText;
	var cardSub:FlxText;
	var cardInfo:FlxText;
	var lerpScore:Float = 0;
	var intendedScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedRating:Float = 0;
	var lastShownScore:Int = -1;

	// top bar
	var sectionText:FlxText;

	// errors
	var errorBG:FlxSprite;
	var errorText:FlxText;

	// audio preview / settle
	var settleTimer:Float = 0;
	var settled:Bool = true;
	var previewKey:String = null;
	var previewing:Bool = false;
	var stopMusicPlay:Bool = false;
	var peekedPlayer:Map<String, String> = [];

	var hasSongs:Bool = false;

	override function create()
	{
		persistentUpdate = true;
		PlayState.isStoryMode = false;

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		if (!prefsLoaded)
		{
			prefsLoaded = true;
			if (FlxG.save.data.nyxFreeplayChar != null)
				chosenCharacter = Std.string(FlxG.save.data.nyxFreeplayChar);
		}
		if (lastDifficultyName == null)
			lastDifficultyName = Difficulty.getDefault();

		entries = NyxFreeplayData.buildEntries();
		for (e in entries)
			if (e.selectable) hasSongs = true;

		Mods.loadTopMod();

		var W:Float = FlxG.width;
		var H:Float = FlxG.height;
		notch = FullScreenScaleMode.gameNotchSize.x;
		leftW = Math.floor(W * 0.34);
		rightW = Math.floor(W * 0.25);
		listX = leftW;
		capW = Std.int(Math.max(300, W - leftW - rightW - 8));
		centerY = topH + (H - topH - botH) / 2;

		buildBackground(W, H);

		if (!hasSongs)
		{
			buildEmpty(W, H);
			super.create();
			return;
		}

		buildList(H);
		buildLeftPanel(W, H);
		buildRightPanel(W, H);
		buildTopBar(W, H);
		buildBottomBar(W, H);
		buildErrorOverlay(W, H);

		// first selection: keep the last one if it still exists, otherwise the first song
		if (curSelected < 0 || curSelected >= entries.length || !entries[curSelected].selectable)
			curSelected = nextSelectable(-1, 1);

		targetY = scrollY = entryY[curSelected];
		select(curSelected, false, true);
		accent = accentTarget;
		applyAccent(accent);

		super.create();
	}

	// ------------------------------------------------------------------------------------------
	// Build
	// ------------------------------------------------------------------------------------------

	function buildBackground(W:Float, H:Float):Void
	{
		add(NyxTheme.rect(0, 0, Std.int(W), Std.int(H), NyxTheme.BG));

		grid = new FlxSprite().makeGraphic(Std.int(W) + 120, Std.int(H) + 120, FlxColor.TRANSPARENT, true);
		var bmp = grid.pixels;
		var r:Rectangle = new Rectangle();
		var gx:Int = 0;
		while (gx < grid.width)
		{
			r.setTo(gx, 0, 1, grid.height);
			bmp.fillRect(r, 0x30FFFFFF);
			gx += 60;
		}
		var gy:Int = 0;
		while (gy < grid.height)
		{
			r.setTo(0, gy, grid.width, 1);
			bmp.fillRect(r, 0x30FFFFFF);
			gy += 60;
		}
		grid.dirty = true;
		grid.scrollFactor.set();
		grid.alpha = 0.35;
		add(grid);
		tintables.push(grid);

		glowL = FlxGradient.createGradientFlxSprite(Std.int(leftW + 80), Std.int(H), [0x66FFFFFF, 0x00FFFFFF], 1, 0);
		glowL.scrollFactor.set();
		add(glowL);
		tintables.push(glowL);

		glowR = FlxGradient.createGradientFlxSprite(Std.int(rightW + 80), Std.int(H), [0x00FFFFFF, 0x4DFFFFFF], 1, 0);
		glowR.setPosition(W - glowR.width, 0);
		glowR.scrollFactor.set();
		add(glowR);
		tintables.push(glowR);

		// scanlines
		var scan:FlxSprite = new FlxSprite().makeGraphic(Std.int(W), Std.int(H), FlxColor.TRANSPARENT, true);
		var sb = scan.pixels;
		var sy:Int = 0;
		while (sy < H)
		{
			r.setTo(0, sy, W, 1);
			sb.fillRect(r, 0x16000000);
			sy += 3;
		}
		scan.dirty = true;
		scan.scrollFactor.set();
		add(scan);
	}

	function buildEmpty(W:Float, H:Float):Void
	{
		var panel:FlxSprite = new FlxSprite(W / 2 - 340, H / 2 - 130, NyxTheme.poly('nyx_empty', 680, 260, 28, NyxTheme.PANEL, NyxTheme.WARN, 2));
		panel.scrollFactor.set();
		add(panel);

		add(NyxTheme.text(panel.x + 20, panel.y + 24, 640, 'NO SONGS FOUND', 36, NyxTheme.WARN, CENTER));
		add(NyxTheme.text(panel.x + 30, panel.y + 86, 620,
			'There are no weeks with songs for the freeplay.\nAdd weeks to the base game or to a mod (mods/<your mod>/weeks)\nand make sure the mod is enabled.', 18, NyxTheme.TEXT, CENTER));

		addButton('BACK', panel.x + 40, panel.y + 190, 260, 44, false, function() exitToMenu());
		addButton('WEEK EDITOR', panel.x + 380, panel.y + 190, 260, 44, true, function()
		{
			persistentUpdate = false;
			MusicBeatState.switchState(new states.editors.WeekEditorState());
		});
	}

	function buildList(H:Float):Void
	{
		var y:Float = 0;
		for (e in entries)
		{
			var h:Float = e.kind == NyxEntry.SONG ? capH + 10 : (e.kind == NyxEntry.MOD ? 58 : 40);
			entryY.push(y + h / 2);
			y += h;
		}

		var poolSize:Int = Std.int(Math.ceil((H - topH - botH) / 34)) + 4;
		for (i in 0...poolSize)
		{
			var cap:NyxCapsule = new NyxCapsule(capW, capH);
			pool.push(cap);
			add(cap);
		}
	}

	function buildLeftPanel(W:Float, H:Float):Void
	{
		var pad:Float = 20 + notch;
		var boxW:Int = Std.int(leftW - 40 - notch);
		charCenterX = pad + boxW / 2;

		// difficulty selector (like the NORM one of V-Slice)
		var diffY:Float = topH + 14;
		var diffBox:FlxSprite = NyxTheme.button(boxW, 48, pad, diffY, true);
		add(diffBox);
		diffArrowL = NyxTheme.text(pad + 8, diffY + 6, 40, '<', 32, NyxTheme.CYAN, CENTER);
		diffArrowR = NyxTheme.text(pad + boxW - 48, diffY + 6, 40, '>', 32, NyxTheme.CYAN, CENTER);
		diffText = NyxTheme.text(pad + 50, diffY + 7, boxW - 100, 'NORMAL', 30, NyxTheme.TEXT, CENTER);
		add(diffArrowL);
		add(diffArrowR);
		add(diffText);
		addHit(pad, diffY, 70, 48, function() changeDifficulty(-1));
		addHit(pad + boxW - 70, diffY, 70, 48, function() changeDifficulty(1));

		// mix selector (only shown for songs with mixes)
		var mixY:Float = diffY + 56;
		mixBox = NyxTheme.button(boxW, 38, pad, mixY);
		add(mixBox);
		mixArrowL = NyxTheme.text(pad + 6, mixY + 4, 30, '<', 24, NyxTheme.MAGENTA, CENTER);
		mixArrowR = NyxTheme.text(pad + boxW - 36, mixY + 4, 30, '>', 24, NyxTheme.MAGENTA, CENTER);
		mixText = NyxTheme.text(pad + 40, mixY + 8, boxW - 80, 'MIX: ORIGINAL', 20, NyxTheme.TEXT, CENTER);
		add(mixArrowL);
		add(mixArrowR);
		add(mixText);
		var mixVisible = function() return currentEntry() != null && currentEntry().mixes.length > 0;
		addHit(pad, mixY, boxW / 2, 38, function() changeMix(-1), mixVisible);
		addHit(pad + boxW / 2, mixY, boxW / 2, 38, function() changeMix(1), mixVisible);

		// character button
		var btnY:Float = H - botH - 62;
		var charBtn:FlxSprite = NyxTheme.button(boxW, 52, pad, btnY);
		add(charBtn);
		charBtnIcon = new HealthIcon('bf', false, false);
		charBtnIcon.scrollFactor.set();
		add(charBtnIcon);
		add(NyxTheme.text(pad + 70, btnY + 5, boxW - 80, 'PLAYING AS  (TAP TO CHANGE)', 12, NyxTheme.DIM));
		charBtnName = NyxTheme.text(pad + 70, btnY + 20, boxW - 80, 'DEFAULT', 24, NyxTheme.TEXT);
		add(charBtnName);
		addHit(pad, btnY, boxW, 52, openCharSelect);

		// holographic platform
		var pw:Int = Std.int(boxW * 0.9);
		var ph:Int = 64;
		floorY = btnY - 26;
		platform = new FlxSprite(charCenterX - pw / 2, floorY - ph / 2 - 2).makeGraphic(pw, ph, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawEllipse(platform, 3, 3, pw - 6, ph - 6, 0x22FFFFFF, {thickness: 3, color: FlxColor.WHITE});
		platform.scrollFactor.set();
		add(platform);
		tintables.push(platform);

		ring = new FlxSprite(platform.x, platform.y).makeGraphic(pw, ph, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawEllipse(ring, 3, 3, pw - 6, ph - 6, FlxColor.TRANSPARENT, {thickness: 2, color: FlxColor.WHITE});
		ring.scrollFactor.set();
		add(ring);
		tintables.push(ring);

		charLayer = new FlxGroup();
		add(charLayer);

		chartWarn = NyxTheme.text(pad, mixY + 46, boxW, '', 16, NyxTheme.WARN, CENTER);
		add(chartWarn);
	}

	function buildRightPanel(W:Float, H:Float):Void
	{
		var x0:Float = W - rightW + 6;
		var w:Float = rightW - 18;

		add(NyxTheme.text(x0, topH + 14, w, 'HIGHSCORE', 26, NyxTheme.MAGENTA, RIGHT));

		var boxW:Int = Std.int(Math.min(40, (w - 6 * 4) / 7));
		var totalW:Float = boxW * 7 + 6 * 4;
		var dx:Float = x0 + w - totalW;
		for (i in 0...7)
		{
			var box:FlxSprite = new FlxSprite(dx + i * (boxW + 4), topH + 46, NyxTheme.poly('nyx_digit_$boxW', boxW, 46, 10, NyxTheme.PANEL_LIGHT, NyxTheme.CYAN, 2));
			box.scrollFactor.set();
			add(box);
			var t:FlxText = NyxTheme.text(box.x, box.y + 6, boxW, '0', 30, NyxTheme.TEXT, CENTER);
			scoreDigits.push(t);
			add(t);
		}
		clearedText = NyxTheme.text(x0, topH + 98, w, 'CLEARED 0%', 18, NyxTheme.CYAN, RIGHT);
		add(clearedText);

		// song card (the "album" of V-Slice)
		var cardH:Int = Std.int(Math.min(270, H - topH - botH - 190));
		var cardY:Float = topH + 134;
		var card:FlxSprite = new FlxSprite(x0, cardY, NyxTheme.poly('nyx_card_${Std.int(w)}x$cardH', Std.int(w), cardH, 26, NyxTheme.PANEL, 0xFF2B3B66, 2));
		card.scrollFactor.set();
		add(card);

		var frame:FlxSprite = new FlxSprite(x0 + w / 2 - 70, cardY + 16, NyxTheme.poly('nyx_cardframe', 140, 140, 22, 0x66000000, FlxColor.WHITE, 2));
		frame.scrollFactor.set();
		add(frame);
		tintables.push(frame);

		cardIcon = new HealthIcon('face', false, false);
		cardIcon.scrollFactor.set();
		add(cardIcon);

		cardTitle = NyxTheme.text(x0 + 10, cardY + 168, w - 20, '', 24, NyxTheme.TEXT, CENTER);
		cardSub = NyxTheme.text(x0 + 10, cardY + 198, w - 20, '', 14, NyxTheme.DIM, CENTER);
		cardInfo = NyxTheme.text(x0 + 10, cardY + 218, w - 20, '', 16, NyxTheme.CYAN, CENTER);
		add(cardTitle);
		add(cardSub);
		add(cardInfo);
	}

	function buildTopBar(W:Float, H:Float):Void
	{
		add(NyxTheme.rect(0, 0, Std.int(W), Std.int(topH), 0xF0050810));
		topLine = NyxTheme.rect(0, topH - 2, Std.int(W), 2, FlxColor.WHITE);
		add(topLine);
		tintables.push(topLine);

		addButton('<', 12 + notch, 8, 46, 40, false, function() exitToMenu());
		add(NyxTheme.text(70 + notch, 8, 400, 'FREEPLAY', 40, NyxTheme.TEXT));

		var sw:Int = Std.int(Math.min(400, W * 0.36));
		var sx:Float = W - sw - 12;
		add(NyxTheme.button(sw, 40, sx, 8));
		sectionText = NyxTheme.text(sx + 10, 14, sw - 20, '', 22, NyxTheme.CYAN, CENTER);
		add(sectionText);
		addHit(sx, 8, sw, 40, function() jumpSection(1));
	}

	function buildBottomBar(W:Float, H:Float):Void
	{
		var y:Float = H - botH;
		add(NyxTheme.rect(0, y, Std.int(W), Std.int(botH), 0xF0050810));
		var line:FlxSprite = NyxTheme.rect(0, y, Std.int(W), 2, FlxColor.WHITE);
		add(line);
		tintables.push(line);

		var cx:Float = listX + 6;
		var cw:Int = Std.int(Math.min(170, (W - leftW - rightW - 24) / 3));
		addButton('MODIFIERS', cx, y + 6, cw, 34, false, openModifiers);
		addButton('RESET SCORE', cx + cw + 8, y + 6, cw, 34, false, openReset);
		addButton('NEXT SECTION', cx + (cw + 8) * 2, y + 6, cw, 34, false, function() jumpSection(1));

		var pw:Int = Std.int(rightW - 18);
		addButton('PLAY', W - pw - 12, y + 3, pw, 40, true, startSong);
	}

	function buildErrorOverlay(W:Float, H:Float):Void
	{
		errorBG = NyxTheme.rect(0, 0, Std.int(W), Std.int(H), FlxColor.BLACK);
		errorBG.alpha = 0.75;
		errorBG.visible = false;
		add(errorBG);

		errorText = NyxTheme.text(50, 0, W - 100, '', 22, NyxTheme.WARN, CENTER);
		errorText.visible = false;
		add(errorText);
	}

	function addButton(label:String, x:Float, y:Float, w:Int, h:Int, accentStyle:Bool, cb:Void->Void):Void
	{
		add(NyxTheme.button(w, h, x, y, accentStyle));
		var size:Int = h >= 44 ? 24 : (h >= 38 ? 20 : 16);
		add(NyxTheme.text(x, y + (h - size) / 2 - 2, w, label, size, accentStyle ? NyxTheme.CYAN : NyxTheme.TEXT, CENTER));
		addHit(x, y, w, h, cb);
	}

	function addHit(x:Float, y:Float, w:Float, h:Float, cb:Void->Void, ?enabled:Void->Bool):Void
	{
		hits.push({x: x, y: y, w: w, h: h, cb: cb, enabled: enabled});
	}

	// ------------------------------------------------------------------------------------------
	// Selection
	// ------------------------------------------------------------------------------------------

	inline function currentEntry():NyxEntry
		return (curSelected >= 0 && curSelected < entries.length) ? entries[curSelected] : null;

	/** Next song (skipping separators) from `from` in `dir`, wrapping around. */
	function nextSelectable(from:Int, dir:Int):Int
	{
		var n:Int = entries.length;
		var i:Int = from;
		for (_ in 0...n)
		{
			i = FlxMath.wrap(i + dir, 0, n - 1);
			if (entries[i].selectable) return i;
		}
		return Std.int(Math.max(0, from));
	}

	function nearestSelectable(pos:Float):Int
	{
		var best:Int = curSelected;
		var bestDist:Float = Math.POSITIVE_INFINITY;
		for (i in 0...entries.length)
		{
			if (!entries[i].selectable) continue;
			var d:Float = Math.abs(entryY[i] - pos);
			if (d < bestDist)
			{
				bestDist = d;
				best = i;
			}
		}
		return best;
	}

	function moveSelection(dir:Int):Void
	{
		select(nextSelectable(curSelected, dir), true, true);
	}

	function jumpSection(dir:Int):Void
	{
		// first song after the next (or previous) week header
		var i:Int = curSelected;
		var n:Int = entries.length;

		if (dir > 0)
		{
			for (_ in 0...n)
			{
				i = FlxMath.wrap(i + 1, 0, n - 1);
				if (entries[i].kind == NyxEntry.WEEK) break;
			}
			select(nextSelectable(i, 1), true, true);
		}
		else
		{
			// go to the start of this week, or the previous one if we're already there
			while (i > 0 && entries[i].kind != NyxEntry.WEEK) i--;
			var first:Int = nextSelectable(i, 1);
			if (first == curSelected)
			{
				i = Std.int(Math.max(0, i - 1));
				while (i > 0 && entries[i].kind != NyxEntry.WEEK) i--;
				first = nextSelectable(i, 1);
			}
			select(first, true, true);
		}
	}

	function select(index:Int, sound:Bool = true, moveScroll:Bool = true):Void
	{
		if (index < 0 || index >= entries.length || !entries[index].selectable) return;

		var changed:Bool = index != curSelected;
		curSelected = index;
		var e:NyxEntry = entries[index];

		if (sound && changed) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		if (moveScroll) targetY = entryY[index];

		// week folder / difficulties of this song (same thing the old freeplay does)
		Mods.currentModDirectory = e.folder;
		PlayState.storyWeek = e.week;
		Difficulty.loadFromWeek();

		var lastIndex:Int = Difficulty.list.indexOf(lastDifficultyName);
		if (e.lastDifficulty != null && Difficulty.list.contains(e.lastDifficulty))
			curDifficulty = Difficulty.list.indexOf(e.lastDifficulty);
		else if (lastIndex > -1)
			curDifficulty = lastIndex;
		else if (Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Difficulty.list.indexOf(Difficulty.getDefault());
		else
			curDifficulty = 0;

		hideError();
		accentTarget = e.color;

		refreshDifficulty();
		refreshMix();
		refreshCard();
		refreshSection();
		refreshCharacter();

		if (changed)
		{
			settled = false;
			settleTimer = 0.7;
		}
	}

	function changeDifficulty(change:Int):Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null || Difficulty.list.length < 2) return;

		curDifficulty = FlxMath.wrap(curDifficulty + change, 0, Difficulty.list.length - 1);
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		lastDifficultyName = Difficulty.getString(curDifficulty, false);
		e.lastDifficulty = lastDifficultyName;

		hideError();
		refreshDifficulty();
		refreshCharacter();
		settled = false;
		settleTimer = 0.5;
	}

	function changeMix(change:Int):Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null || e.mixes.length < 1) return;

		e.mixIndex = FlxMath.wrap(e.mixIndex + change, 0, e.mixes.length);
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		hideError();
		refreshMix();
		refreshDifficulty();
		refreshCard();
		refreshCharacter();
		settled = false;
		settleTimer = 0.5;
	}

	// ------------------------------------------------------------------------------------------
	// Refresh the UI
	// ------------------------------------------------------------------------------------------

	function refreshDifficulty():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		var multi:Bool = Difficulty.list.length > 1;
		diffText.text = Difficulty.getString(curDifficulty).toUpperCase();
		diffArrowL.visible = diffArrowR.visible = multi;

		intendedScore = Highscore.getScore(e.scoreKey(), curDifficulty);
		intendedRating = Highscore.getRating(e.scoreKey(), curDifficulty);

		chartWarn.text = chartExists(e, curDifficulty) ? '' : 'CHART NOT FOUND\n' + chartFileName(e, curDifficulty) + '.json';
	}

	function refreshMix():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		var show:Bool = e.mixes.length > 0;
		mixBox.visible = mixText.visible = mixArrowL.visible = mixArrowR.visible = show;
		mixText.text = 'MIX: ' + e.mixName().toUpperCase();
	}

	function refreshCard():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		Mods.currentModDirectory = e.folder;
		cardIcon.changeIcon(e.iconName(), false);
		cardIcon.scale.set(0.8, 0.8);
		cardIcon.updateHitbox();
		var x0:Float = FlxG.width - rightW + 6;
		var w:Float = rightW - 18;
		cardIcon.setPosition(x0 + w / 2 - cardIcon.width / 2, topH + 134 + 16 + 70 - cardIcon.height / 2);

		cardTitle.text = e.label.toUpperCase();
		cardTitle.size = e.label.length > 18 ? 18 : 24;
		cardSub.text = e.weekLabel.toUpperCase() + '  /  ' + e.modLabel.toUpperCase();
		cardInfo.text = e.mixName().toUpperCase();
	}

	function refreshSection():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;
		var t:String = e.modLabel.toUpperCase() + ' / ' + e.weekLabel.toUpperCase();
		sectionText.text = t;
		sectionText.size = t.length > 28 ? 16 : 22;
	}

	function applyAccent(c:FlxColor):Void
	{
		for (spr in tintables)
			spr.color = c;
	}

	// ------------------------------------------------------------------------------------------
	// Character
	// ------------------------------------------------------------------------------------------

	/** Character forced by the player or by the mix (null = the one of the chart). */
	function forcedCharacter(e:NyxEntry):String
	{
		if (chosenCharacter != null && NyxFreeplayData.isPlayable(chosenCharacter, e.folder))
			return chosenCharacter;

		var mix = e.currentMix();
		if (mix != null && mix.player != null && mix.player.length > 0)
			return mix.player;
		return null;
	}

	function peekKey(e:NyxEntry, diff:Int):String
		return e.folder + '|' + chartFileName(e, diff);

	function refreshCharacter():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		var forced:String = forcedCharacter(e);
		var shown:String = forced;
		if (shown == null)
		{
			var peeked:String = peekedPlayer.get(peekKey(e, curDifficulty));
			shown = (peeked != null) ? peeked : (shownCharName != null ? shownCharName : 'bf');
		}
		showCharacter(shown, e);

		var info:NyxPlayable = NyxFreeplayData.findPlayable(shown, e.folder);
		charBtnIcon.changeIcon(info != null ? info.icon : shown, false);
		charBtnIcon.scale.set(0.4, 0.4);
		charBtnIcon.updateHitbox();
		var pad:Float = 20 + notch;
		var btnY:Float = FlxG.height - botH - 62;
		charBtnIcon.setPosition(pad + 34 - charBtnIcon.width / 2, btnY + 26 - charBtnIcon.height / 2);

		charBtnName.text = (forced != null) ? shown.toUpperCase() : 'DEFAULT  (' + shown.toUpperCase() + ')';
		charBtnName.size = charBtnName.text.length > 22 ? 16 : 22;
	}

	function showCharacter(name:String, e:NyxEntry):Void
	{
		if (name == shownCharName && charSprite != null) return;
		shownCharName = name;

		Mods.currentModDirectory = e.folder;

		var next:Character = null;
		try
		{
			// pico-speaker & friends need the PlayState, skip them in the menu
			if (name == 'pico-speaker') name = 'pico-playable';
			next = new Character(0, 0, name, true);
			next.flipX = !next.flipX; // look at the list
			next.scrollFactor.set();

			var maxH:Float = floorY - (topH + 130);
			var maxW:Float = leftW - 30;
			var sx:Float = next.scale.x;
			var sy:Float = next.scale.y;
			var fit:Float = Math.min(1.0, Math.min(maxH / (next.frameHeight * sy), maxW / (next.frameWidth * sx)));
			next.scale.set(sx * fit, sy * fit);

			// the sprite scales from its center, so place it by its visual center / bottom
			next.x = charCenterX - next.frameWidth / 2 + next.offset.x;
			next.y = floorY - next.frameHeight * (1 + next.scale.y) / 2 + next.offset.y;
			next.alpha = 0;
			FlxTween.tween(next, {alpha: 1}, 0.25);
		}
		catch (ex:Dynamic)
		{
			trace('Nyx Freeplay: could not load character "$name": $ex');
			if (next != null) next.destroy();
			next = null;
		}

		if (charSprite != null)
		{
			charLayer.remove(charSprite, true);
			charSprite.destroy();
		}
		charSprite = next;
		if (next != null) charLayer.add(next);
	}

	function openCharSelect():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		persistentUpdate = false;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		openSubState(new NyxCharSelectSubState(NyxFreeplayData.getPlayable(e.folder), chosenCharacter, function(name:String)
		{
			chosenCharacter = name;
			FlxG.save.data.nyxFreeplayChar = name;
			FlxG.save.flush();
			shownCharName = null; // force the reload
			refreshCharacter();
		}));
	}

	// ------------------------------------------------------------------------------------------
	// Charts
	// ------------------------------------------------------------------------------------------

	function chartFileName(e:NyxEntry, diff:Int):String
		return Highscore.formatSong(e.chartName(), diff);

	function chartExists(e:NyxEntry, diff:Int):Bool
	{
		Mods.currentModDirectory = e.folder;
		var path:String = Paths.json(Paths.formatToSongPath(e.songName) + '/' + chartFileName(e, diff));
		#if MODS_ALLOWED
		if (FileSystem.exists(path)) return true;
		#end
		return Assets.exists(path);
	}

	/** Reads the player of the chart (to show the right character when the player didn't choose one). */
	function peekPlayer(e:NyxEntry):Void
	{
		var key:String = peekKey(e, curDifficulty);
		if (peekedPlayer.exists(key)) return;

		Mods.currentModDirectory = e.folder;
		try
		{
			var chart = Song.getChart(chartFileName(e, curDifficulty), Paths.formatToSongPath(e.songName));
			if (chart != null && chart.player1 != null)
				peekedPlayer.set(key, chart.player1);
		}
		catch (ex:Dynamic) {}
	}

	// ------------------------------------------------------------------------------------------
	// Audio preview
	// ------------------------------------------------------------------------------------------

	function onSettled():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		peekPlayer(e);
		refreshCharacter();
		playPreview(e);
	}

	function playPreview(e:NyxEntry):Void
	{
		var key:String = e.folder + '|' + Paths.formatToSongPath(e.songName);
		if (key == previewKey) return;

		try
		{
			Mods.currentModDirectory = e.folder;
			var inst = Paths.inst(e.songName);
			if (inst == null) return;

			previewKey = key;
			FlxG.sound.playMusic(inst, 0);
			if (FlxG.sound.music != null)
			{
				// skip the very beginning of the song
				var len:Float = FlxG.sound.music.length;
				if (len > 30000) FlxG.sound.music.time = len * 0.2;
				FlxTween.tween(FlxG.sound.music, {volume: 0.7}, 1);
				previewing = true;
			}
		}
		catch (ex:Dynamic)
		{
			trace('Nyx Freeplay: no preview for "${e.songName}": $ex');
		}
	}

	// ------------------------------------------------------------------------------------------
	// Start / exit
	// ------------------------------------------------------------------------------------------

	function startSong():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null || !e.selectable) return;

		persistentUpdate = false;
		Mods.currentModDirectory = e.folder;

		var folder:String = Paths.formatToSongPath(e.songName);
		var file:String = chartFileName(e, curDifficulty);

		try
		{
			Song.loadFromJson(file, folder);
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;

			// the character: chosen by the player, forced by the mix, or the one of the chart
			var forced:String = forcedCharacter(e);
			if (forced != null && PlayState.SONG != null)
				PlayState.SONG.player1 = forced;

			// every mix has its own score
			Song.scoreKey = e.scoreKey();

			trace('CURRENT WEEK: ' + WeekData.getWeekFileName());
		}
		catch (ex:haxe.Exception)
		{
			trace('ERROR! ${ex.message}');

			var errorStr:String = ex.message;
			if (errorStr.contains('There is no TEXT asset with an ID of'))
				errorStr = 'Missing file: ' + file + '.json';
			else
				errorStr += '\n\n' + ex.stack;

			showError('ERROR WHILE LOADING CHART:\n$errorStr');
			persistentUpdate = true;
			return;
		}

		@:privateAccess
		if (PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
		{
			trace('CHANGED MOD DIRECTORY, RELOADING STUFF');
			Paths.freeGraphicsFromMemory();
		}

		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		#if !SHOW_LOADING_SCREEN
		FlxG.sound.music.stop();
		#end
		stopMusicPlay = true;

		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
	}

	function showError(text:String):Void
	{
		errorText.text = text;
		errorText.screenCenter(Y);
		errorText.visible = errorBG.visible = true;
		FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function hideError():Void
	{
		if (errorBG == null) return;
		errorText.visible = errorBG.visible = false;
	}

	function exitToMenu():Void
	{
		persistentUpdate = false;
		FlxG.sound.play(Paths.sound('cancelMenu'));
		MusicBeatState.switchState(new MainMenuState());
	}

	function openModifiers():Void
	{
		persistentUpdate = false;
		openSubState(new GameplayChangersSubstate());
	}

	function openReset():Void
	{
		var e:NyxEntry = currentEntry();
		if (e == null) return;

		persistentUpdate = false;
		openSubState(new ResetScoreSubState(e.scoreKey(), curDifficulty, e.iconName()));
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	override function closeSubState()
	{
		persistentUpdate = true;
		FlxG.inputs.reset();
		super.closeSubState();
		if (hasSongs)
		{
			refreshDifficulty(); // the score may have been reset
			lerpScore = intendedScore;
			lastShownScore = -1;
		}
	}

	// ------------------------------------------------------------------------------------------
	// Update
	// ------------------------------------------------------------------------------------------

	override function update(elapsed:Float)
	{
		time += elapsed;

		if (!hasSongs)
		{
			updateEmpty(elapsed);
			super.update(elapsed);
			return;
		}

		if (FlxG.sound.music != null && !previewing && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * elapsed;

		handleTouch(elapsed);
		handleKeys(elapsed);

		updateList(elapsed);
		updateVisuals(elapsed);
		updateScore(elapsed);

		if (!settled)
		{
			settleTimer -= elapsed;
			if (settleTimer <= 0 && !tDrag)
			{
				settled = true;
				onSettled();
			}
		}

		super.update(elapsed);
	}

	function updateEmpty(elapsed:Float):Void
	{
		grid.x = -((time * 14) % 60);
		grid.y = -((time * 8) % 60);

		if (TouchUtil.justReleased)
			onTap(tStartX, tStartY);
		if (TouchUtil.justPressed && TouchUtil.input != null)
		{
			tStartX = TouchUtil.input.screenX;
			tStartY = TouchUtil.input.screenY;
		}

		if (controls.BACK #if android || FlxG.android.justReleased.BACK #end)
			exitToMenu();
	}

	function handleTouch(elapsed:Float):Void
	{
		var inp = TouchUtil.input;

		if (TouchUtil.justPressed && inp != null)
		{
			tDown = true;
			tDrag = false;
			tStartX = inp.screenX;
			tStartY = inp.screenY;
			tLastY = tStartY;
			tVel = 0;
			tOnList = tStartX >= listX - 30 && tStartX <= FlxG.width - rightW + 30 && tStartY > topH && tStartY < FlxG.height - botH;
		}

		if (tDown && TouchUtil.pressed && inp != null)
		{
			var sy:Float = inp.screenY;
			if (tOnList)
			{
				if (!tDrag && Math.abs(sy - tStartY) > 12)
					tDrag = true;

				if (tDrag)
				{
					var dy:Float = sy - tLastY;
					targetY -= dy;
					targetY = FlxMath.bound(targetY, entryY[0], entryY[entryY.length - 1]);
					scrollY = targetY;
					if (elapsed > 0) tVel = FlxMath.lerp(tVel, dy / elapsed, 0.4);

					var near:Int = nearestSelectable(scrollY);
					if (near != curSelected) select(near, true, false);
				}
			}
			tLastY = sy;
		}

		if (tDown && (TouchUtil.justReleased || !TouchUtil.pressed))
		{
			tDown = false;
			if (tDrag)
			{
				// a little inertia and then snap to the closest song
				var projected:Float = FlxMath.bound(targetY - tVel * 0.18, entryY[0], entryY[entryY.length - 1]);
				select(nearestSelectable(projected), false, true);
				tDrag = false;
			}
			else
			{
				onTap(tStartX, tStartY);
			}
		}
	}

	function onTap(px:Float, py:Float):Void
	{
		if (errorBG != null && errorBG.visible)
		{
			hideError();
			return;
		}

		for (h in hits)
		{
			if (h.enabled != null && !h.enabled()) continue;
			if (px >= h.x && px <= h.x + h.w && py >= h.y && py <= h.y + h.h)
			{
				h.cb();
				return;
			}
		}

		if (!hasSongs) return;

		for (cap in pool)
		{
			if (!cap.hits(px, py)) continue;

			if (cap.entry.selectable)
			{
				if (cap.entryIndex == curSelected)
					startSong();
				else
					select(cap.entryIndex, true, true);
			}
			else
			{
				select(nextSelectable(cap.entryIndex, 1), true, true);
			}
			return;
		}
	}

	function handleKeys(elapsed:Float):Void
	{
		if (controls.UI_UP_P)
		{
			moveSelection(-1);
			holdTime = 0;
		}
		if (controls.UI_DOWN_P)
		{
			moveSelection(1);
			holdTime = 0;
		}
		if (controls.UI_DOWN || controls.UI_UP)
		{
			var last:Int = Math.floor((holdTime - 0.5) * 10);
			holdTime += elapsed;
			var now:Int = Math.floor((holdTime - 0.5) * 10);
			if (holdTime > 0.5 && now - last > 0)
				moveSelection(controls.UI_UP ? -1 : 1);
		}

		if (FlxG.mouse.wheel != 0)
			moveSelection(FlxG.mouse.wheel > 0 ? -1 : 1);

		if (controls.UI_LEFT_P) changeDifficulty(-1);
		else if (controls.UI_RIGHT_P) changeDifficulty(1);

		if (FlxG.keys.justPressed.Q) changeMix(-1);
		else if (FlxG.keys.justPressed.E) changeMix(1);
		if (FlxG.keys.justPressed.PAGEUP) jumpSection(-1);
		else if (FlxG.keys.justPressed.PAGEDOWN) jumpSection(1);
		if (FlxG.keys.justPressed.TAB) openCharSelect();

		if (controls.ACCEPT) startSong();
		else if (FlxG.keys.justPressed.CONTROL) openModifiers();
		else if (controls.RESET) openReset();

		if (controls.BACK #if android || FlxG.android.justReleased.BACK #end)
		{
			if (errorBG.visible) hideError();
			else exitToMenu();
		}
	}

	function updateList(elapsed:Float):Void
	{
		if (!tDrag)
			scrollY = FlxMath.lerp(targetY, scrollY, Math.exp(-elapsed * 12));

		var viewHalf:Float = (FlxG.height - topH - botH) / 2 + 60;
		var topEdge:Float = scrollY - viewHalf;
		var bottomEdge:Float = scrollY + viewHalf;
		var n:Int = entries.length;

		while (firstVisible > 0 && entryY[firstVisible] > topEdge) firstVisible--;
		while (firstVisible < n - 1 && entryY[firstVisible] < topEdge) firstVisible++;

		var slot:Int = 0;
		var i:Int = firstVisible;
		while (i < n && entryY[i] <= bottomEdge && slot < pool.length)
		{
			var cap:NyxCapsule = pool[slot];
			var e:NyxEntry = entries[i];
			var isSong:Bool = e.kind == NyxEntry.SONG;
			var rowH:Float = isSong ? capH : 34;

			var cy:Float = centerY + (entryY[i] - scrollY);
			var norm:Float = Math.abs(cy - centerY) / ((FlxG.height - topH - botH) / 2);
			var sel:Bool = i == curSelected;

			// first place it where it is, then bind (the icon is placed relative to the capsule)
			var wantX:Float = listX + norm * norm * 60 + (sel ? -26 : 0);
			cap.selectShift = FlxMath.lerp(wantX, cap.selectShift, Math.exp(-elapsed * 14));
			if (cap.entryIndex != i) cap.selectShift = wantX;

			cap.setPosition(cap.selectShift, cy - rowH / 2);
			if (cap.entryIndex != i)
				cap.bind(e, i);

			cap.setSelected(sel);
			cap.setFade(sel ? 1 : Math.max(0.25, 1 - norm * 0.6));
			cap.visible = true;

			slot++;
			i++;
		}

		for (s in slot...pool.length)
		{
			if (pool[s].entryIndex != -1) pool[s].unbind();
			pool[s].visible = false;
		}
	}

	function updateVisuals(elapsed:Float):Void
	{
		grid.x = -((time * 14) % 60);
		grid.y = -((time * 8) % 60);

		accent = FlxColor.interpolate(accent, accentTarget, 1 - Math.exp(-elapsed * 5));
		applyAccent(accent);

		var pulse:Float = (time * 0.9) % 1;
		ring.scale.set(1 + pulse * 0.25, 1 + pulse * 0.25);
		ring.alpha = 1 - pulse;

		danceTimer -= elapsed;
		if (danceTimer <= 0)
		{
			danceTimer = 0.6;
			if (charSprite != null) charSprite.dance();
		}
	}

	function updateScore(elapsed:Float):Void
	{
		lerpScore = FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 20));
		if (Math.abs(lerpScore - intendedScore) < 1) lerpScore = intendedScore;
		lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));
		if (Math.abs(lerpRating - intendedRating) <= 0.001) lerpRating = intendedRating;

		var shown:Int = Math.round(lerpScore);
		if (shown == lastShownScore) return;
		lastShownScore = shown;

		var str:String = Std.string(shown);
		while (str.length < 7) str = '0' + str;
		if (str.length > 7) str = str.substr(str.length - 7);
		var started:Bool = false;
		for (i in 0...7)
		{
			var ch:String = str.charAt(i);
			if (ch != '0') started = true;
			scoreDigits[i].text = ch;
			scoreDigits[i].alpha = (started || i == 6) ? 1 : 0.3;
		}
		clearedText.text = 'CLEARED ' + CoolUtil.floorDecimal(lerpRating * 100, 2) + '%';
	}

	override function destroy():Void
	{
		super.destroy();

		FlxG.autoPause = ClientPrefs.data.autoPause;
		if (previewing && !stopMusicPlay)
		{
			Mods.loadTopMod();
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		}
		else if (!stopMusicPlay && FlxG.sound.music != null && !FlxG.sound.music.playing)
		{
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		}
	}
}
