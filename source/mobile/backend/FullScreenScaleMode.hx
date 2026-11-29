package mobile.backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.system.scaleModes.BaseScaleMode;
import flixel.util.FlxAxes;

using StringTools;

/**
 * Widescreen scale mode, based on the `FullScreenScaleMode` from V-Slice (FNF mobile).
 *
 * Instead of letterboxing the 1280x720 game, it keeps the height at 720 and EXTENDS the
 * width (`FlxG.width`) to match the screen, up to `maxAspectRatio` (20:9 by default, so 1600x720).
 * Anything wider than that gets centered black bars.
 *
 * Because `FlxG.width` changes, everything that already uses `FlxG.width` (cameras, hitbox, menus,
 * Lua `screenWidth`...) adapts by itself. The rest of the engine can use:
 *  - `FullScreenScaleMode.gameCutoutSize.x`  -> extra width (in game pixels) compared to 16:9
 *  - `FullScreenScaleMode.centerOffsetX`     -> offset to center a layout designed for 1280px
 *  - `FullScreenScaleMode.fitBackground()`   -> make a background cover the whole screen
 *  - `FullScreenScaleMode.getStrumOffset()`  -> strumline offset (same idea as V-Slice)
 *
 * Only active on mobile and only when the screen is wider than 16:9. On every other case it
 * behaves like the regular RatioScaleMode (centered 16:9 with black bars).
 */
class FullScreenScaleMode extends BaseScaleMode
{
	/** Maximum aspect ratio the game will stretch to (width, height). */
	public static var maxAspectRatio:FlxPoint = FlxPoint.get(20, 9);

	/** Extra width compared to 16:9, in DEVICE pixels. */
	public static var cutoutSize:FlxPoint = FlxPoint.get(0, 0);

	/** Extra width compared to 16:9, in GAME pixels (`FlxG.width - FlxG.initialWidth`). */
	public static var gameCutoutSize:FlxPoint = FlxPoint.get(0, 0);

	/** Notch/cutout of the device in device pixels (only if you feed it with `setNotch`). */
	public static var notchPosition:FlxPoint = FlxPoint.get(0, 0);
	public static var notchSize:FlxPoint = FlxPoint.get(0, 0);

	/** Notch/cutout in game pixels. */
	public static var gameNotchPosition:FlxPoint = FlxPoint.get(0, 0);
	public static var gameNotchSize:FlxPoint = FlxPoint.get(0, 0);

	/** Size of the screen in device pixels. */
	public static var logicalSize:FlxPoint = FlxPoint.get(0, 0);

	/** `FlxG.width / FlxG.width` of the 16:9 base and of the real screen. */
	public static var gameRatio:Float = -1;
	public static var screenRatio:Float = -1;

	/** How much wider the game is compared to the original size (1 = 16:9). */
	public static var wideScale:FlxPoint = FlxPoint.get(1, 1);

	/** Axis on which the screen is bigger than 16:9. */
	public static var ratioAxis:FlxAxes = FlxAxes.X;

	public static var instance:FullScreenScaleMode = null;

	/** What the player chose in the options (`ClientPrefs.data.wideScreen`). Applied on the next state. */
	public static var preferred:Bool = true;

	/** `true` while the current state asked for plain 16:9 (editors). */
	public static var restricted(default, null):Bool = false;

	/** `true` while the game is really being extended (read only). */
	public static var active(default, null):Bool = false;

	/** States that must always be 16:9. Prefixes match the full class name. */
	public static var restrictedPrefixes:Array<String> = ['states.editors.'];
	public static var restrictedExceptions:Array<String> = ['states.editors.MasterEditorMenu'];
	/** Add full class names here (for example from a script) to force 16:9 on them. */
	public static var restrictedStates:Array<String> = [];

	/** Offset needed to center something that was designed for a 1280px wide screen. */
	public static var centerOffsetX(get, never):Float;

	static var rawNotchPosition:FlxPoint = FlxPoint.get(0, 0);
	static var rawNotchSize:FlxPoint = FlxPoint.get(0, 0);

	public function new(?startPreferred:Bool)
	{
		super();
		instance = this;
		preferred = startPreferred ?? readSavedPreference();
	}

	static function readSavedPreference():Bool
	{
		if (FlxG.save != null && FlxG.save.data != null && Reflect.hasField(FlxG.save.data, 'wideScreen'))
			return FlxG.save.data.wideScreen == true;
		return true;
	}

	static inline function wantsWide():Bool
	{
		#if mobile
		return preferred && !restricted;
		#else
		return false;
		#end
	}

	// ------------------------------------------------------------------------------------------
	// Scale mode
	// ------------------------------------------------------------------------------------------

	override public function onMeasure(Width:Int, Height:Int):Void
	{
		final oldWidth:Int = FlxG.width;
		final oldHeight:Int = FlxG.height;

		// always start from the original size, same thing BaseScaleMode does
		untyped FlxG.width = FlxG.initialWidth;
		untyped FlxG.height = FlxG.initialHeight;

		wideScale.set(1, 1);
		cutoutSize.set(0, 0);
		gameCutoutSize.set(0, 0);

		updateGameSize(Width, Height);
		updateDeviceSize(Width, Height);
		updateScaleOffset();
		adjustGameSize();
		updateNotch();
		updateGamePosition();

		resizeCameras(oldWidth, oldHeight);
	}

	override function updateGameSize(Width:Int, Height:Int):Void
	{
		gameRatio = FlxG.width / FlxG.height;
		screenRatio = Width / Height;
		ratioAxis = screenRatio < gameRatio ? FlxAxes.Y : FlxAxes.X;

		logicalSize.set(Width, Height);
		active = wantsWide() && ratioAxis == FlxAxes.X;

		if (ratioAxis == FlxAxes.Y)
		{
			gameSize.x = Width;
			logicalSize.y = Math.ceil(gameSize.x / gameRatio);
			gameSize.y = logicalSize.y;
		}
		else
		{
			gameSize.y = Height;
			logicalSize.x = Math.ceil(gameSize.y * gameRatio);
			gameSize.x = active ? Width : logicalSize.x;
		}
	}

	override function updateScaleOffset():Void
	{
		// the scale always comes from the 16:9 area, so a wider FlxG.width doesn't shrink the game
		final s:Float = (ratioAxis == FlxAxes.X) ? (logicalSize.y / FlxG.initialHeight) : (logicalSize.x / FlxG.initialWidth);
		scale.set(s, s);
		updateOffsetX();
		updateOffsetY();
	}

	override function updateOffsetX():Void
	{
		offset.x = Math.ceil((deviceSize.x - gameSize.x) * 0.5);
	}

	override function updateOffsetY():Void
	{
		offset.y = Math.ceil((deviceSize.y - gameSize.y) * 0.5);
	}

	/** Extends `FlxG.width` so it fills the screen (clamped to `maxAspectRatio`). */
	function adjustGameSize():Void
	{
		if (!active)
			return;

		var gameWidth:Float = gameSize.x / scale.x;
		final maxWidth:Float = FlxG.initialHeight * (maxAspectRatio.x / maxAspectRatio.y);
		if (gameWidth > maxWidth)
		{
			gameWidth = maxWidth;
			gameSize.x = gameWidth * scale.x; // bars on both sides
		}

		final wideWidth:Int = Math.ceil(gameWidth - 0.01);
		if (wideWidth <= FlxG.initialWidth)
			return; // plain 16:9 screen, nothing to extend

		untyped FlxG.width = wideWidth;
		wideScale.x = FlxG.width / FlxG.initialWidth;
		gameCutoutSize.set(FlxG.width - FlxG.initialWidth, 0);
		cutoutSize.set(gameCutoutSize.x * scale.x, 0);
		updateOffsetX();
	}

	function updateNotch():Void
	{
		if (!active)
		{
			notchPosition.set(0, 0);
			notchSize.set(0, 0);
			gameNotchPosition.set(0, 0);
			gameNotchSize.set(0, 0);
			return;
		}

		notchPosition.copyFrom(rawNotchPosition);
		notchSize.copyFrom(rawNotchSize);
		gameNotchPosition.set(notchPosition.x / scale.x, notchPosition.y / scale.y);
		gameNotchSize.set(notchSize.x / scale.x, notchSize.y / scale.y);
	}

	/**
	 * Cameras keep the size they were created with, so the full screen ones
	 * are resized when `FlxG.width` changes (new cameras already use the new size).
	 */
	function resizeCameras(oldWidth:Int, oldHeight:Int):Void
	{
		if (FlxG.cameras == null || (FlxG.width == oldWidth && FlxG.height == oldHeight))
			return;

		for (cam in FlxG.cameras.list)
		{
			if (cam != null && cam.width == oldWidth && cam.height == oldHeight)
			{
				cam.width = FlxG.width;
				cam.height = FlxG.height;
			}
		}
	}

	// ------------------------------------------------------------------------------------------
	// Runtime control
	// ------------------------------------------------------------------------------------------

	/** Re-measures the game with the current screen size and notifies everything that listens to resizes. */
	public static function remeasure():Void
	{
		if (instance == null || FlxG.game == null || FlxG.scaleMode != instance)
			return;

		final w:Int = FlxG.stage.stageWidth;
		final h:Int = FlxG.stage.stageHeight;
		FlxG.resizeGame(w, h);

		for (cam in FlxG.cameras.list)
		{
			if (cam != null)
				cam.onResize();
		}
		FlxG.signals.gameResized.dispatch(w, h);
	}

	/**
	 * Called by every `MusicBeatState` when it's created (before its cameras exist),
	 * so editors can go back to 16:9 and the option from the menu gets applied.
	 */
	public static function updateForState(state:Dynamic):Void
	{
		if (instance == null)
			return;

		restricted = isRestricted(Type.getClassName(Type.getClass(state)));

		final shouldBeActive:Bool = wantsWide() && ratioAxis == FlxAxes.X;
		if (shouldBeActive != active)
			remeasure();
	}

	static function isRestricted(className:String):Bool
	{
		if (restrictedStates.contains(className))
			return true;
		if (restrictedExceptions.contains(className))
			return false;
		for (prefix in restrictedPrefixes)
		{
			if (className.startsWith(prefix))
				return true;
		}
		return false;
	}

	/** Feed the real screen cutout here (device pixels) if your platform can provide it. */
	public static function setNotch(x:Float, y:Float, width:Float, height:Float):Void
	{
		rawNotchPosition.set(x, y);
		rawNotchSize.set(width, height);
		remeasure();
	}

	// ------------------------------------------------------------------------------------------
	// Helpers for the rest of the engine / scripts
	// ------------------------------------------------------------------------------------------

	static function get_centerOffsetX():Float
	{
		return (FlxG.width - FlxG.initialWidth) / 2;
	}

	/**
	 * Makes a background cover the whole screen (keeps aspect ratio) and centers it.
	 * @param minScale never go below this scale (the menus use 1.175 for their parallax)
	 */
	public static function fitBackground(spr:FlxSprite, minScale:Float = 1):FlxSprite
	{
		if (spr == null || spr.frameWidth <= 0 || spr.frameHeight <= 0)
			return spr;

		final cover:Float = Math.max(FlxG.width / spr.frameWidth, FlxG.height / spr.frameHeight);
		final s:Float = Math.max(minScale, cover);
		spr.scale.set(s, s);
		spr.updateHitbox();
		spr.screenCenter();
		return spr;
	}

	/**
	 * Extra X offset for the strumlines (same proportions V-Slice uses: opponent 0.4, player 0.2 of the
	 * cutout) so both sides keep a similar margin from the screen edges. Middlescroll only
	 * moves the opponent lanes a bit so they stay symmetrical.
	 */
	public static function getStrumOffset(player:Int, middleScroll:Bool):Float
	{
		if (!active)
			return 0;

		final cutout:Float = gameCutoutSize.x;
		if (middleScroll)
			return player == 1 ? 0 : cutout * 0.25;
		return player == 1 ? cutout * 0.2 : cutout * 0.4;
	}
}
