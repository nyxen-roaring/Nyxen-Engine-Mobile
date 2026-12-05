package objects;

import flixel.graphics.FlxGraphic;
import flixel.util.FlxSpriteUtil;
import flixel.text.FlxText.FlxTextAlign;

/**
 * Colors and procedural graphics for the Nyx Freeplay (futuristic style).
 * Nothing here needs image files, so it works the same in the base game and in any mod.
 */
class NyxTheme
{
	public static inline var BG:FlxColor = 0xFF04060E;
	public static inline var PANEL:FlxColor = 0xE60A1226;
	public static inline var PANEL_LIGHT:FlxColor = 0xF0121C3A;
	public static inline var CYAN:FlxColor = 0xFF00E5FF;
	public static inline var MAGENTA:FlxColor = 0xFFFF2BD6;
	public static inline var TEXT:FlxColor = 0xFFE8F6FF;
	public static inline var DIM:FlxColor = 0xFF7B8CAD;
	public static inline var WARN:FlxColor = 0xFFFF5470;

	/**
	 * A panel with two cut corners (top-left and bottom-right). The graphic is cached by key,
	 * so every capsule/button of the same size shares the same bitmap.
	 */
	public static function poly(key:String, w:Int, h:Int, chamfer:Int, fill:FlxColor, ?line:FlxColor, thickness:Float = 2):FlxGraphic
	{
		var cached:FlxGraphic = FlxG.bitmap.get(key);
		if (cached != null && cached.bitmap != null) return cached;

		var spr:FlxSprite = new FlxSprite().makeGraphic(w, h, FlxColor.TRANSPARENT, true, key);
		var pad:Float = thickness / 2;
		var c:Float = chamfer;
		var pts:Array<FlxPoint> = [
			FlxPoint.get(c, pad),
			FlxPoint.get(w - pad, pad),
			FlxPoint.get(w - pad, h - c),
			FlxPoint.get(w - c, h - pad),
			FlxPoint.get(pad, h - pad),
			FlxPoint.get(pad, c)
		];

		if (line != null)
			FlxSpriteUtil.drawPolygon(spr, pts, fill, {thickness: thickness, color: line});
		else
			FlxSpriteUtil.drawPolygon(spr, pts, fill);

		for (p in pts) p.put();

		var graphic:FlxGraphic = spr.graphic;
		graphic.persist = true;
		graphic.destroyOnNoUse = false;
		spr.destroy();
		return graphic;
	}

	public static function text(x:Float, y:Float, width:Float, str:String, size:Int = 24, color:FlxColor = TEXT, align:FlxTextAlign = FlxTextAlign.LEFT):FlxText
	{
		var t:FlxText = new FlxText(x, y, width, str, size);
		t.setFormat(Paths.font('vcr.ttf'), size, color, align);
		t.scrollFactor.set();
		t.antialiasing = ClientPrefs.data.antialiasing;
		return t;
	}

	public static function rect(x:Float, y:Float, w:Int, h:Int, color:FlxColor = FlxColor.WHITE):FlxSprite
	{
		var s:FlxSprite = new FlxSprite(x, y).makeGraphic(Std.int(Math.max(1, w)), Std.int(Math.max(1, h)), color);
		s.scrollFactor.set();
		return s;
	}

	/** Button background (cached). */
	public static function button(w:Int, h:Int, x:Float, y:Float, ?accent:Bool = false):FlxSprite
	{
		var key:String = 'nyx_btn_${w}x${h}' + (accent ? '_a' : '');
		var s:FlxSprite = new FlxSprite(x, y, poly(key, w, h, Std.int(h * 0.3), accent ? 0xF0123A4A : PANEL, accent ? CYAN : 0xFF2B3B66, 2));
		s.scrollFactor.set();
		return s;
	}

	/** Mixes two colors (0 = a, 1 = b). */
	public static inline function mix(a:FlxColor, b:FlxColor, t:Float):FlxColor
		return FlxColor.interpolate(a, b, t);
}
