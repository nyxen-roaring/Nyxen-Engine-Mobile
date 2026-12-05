package objects;

import backend.NyxFreeplayData.NyxEntry;

/**
 * One row of the Nyx Freeplay. The state keeps a small pool of these and re-binds them while scrolling,
 * so lists with hundreds of songs (big mods) stay smooth.
 * It can be a song capsule or a separator (week / mod).
 */
class NyxCapsule extends FlxSpriteGroup
{
	public var entry:NyxEntry = null;
	public var entryIndex:Int = -1;
	public var panelW:Int;
	public var panelH:Int;
	public var isSelected:Bool = false;
	public var selectShift:Float = 0; // animated by the state (selected capsules slide to the left)

	var glow:FlxSprite;
	var fill:FlxSprite;
	var outline:FlxSprite;
	var bar:FlxSprite;
	var icon:HealthIcon;
	var title:FlxText;
	var sub:FlxText;
	var badge:FlxText;

	var hBox:FlxSprite;
	var hLine:FlxSprite;
	var hText:FlxText;

	var fade:Float = 1;

	public function new(w:Int, h:Int)
	{
		super();
		panelW = w;
		panelH = h;
		var c:Int = Std.int(h * 0.28);

		glow = new FlxSprite(-6, -6, NyxTheme.poly('nyx_glow_${w}x$h', w + 12, h + 12, c + 4, FlxColor.TRANSPARENT, 0x66FFFFFF, 6));
		fill = new FlxSprite(0, 0, NyxTheme.poly('nyx_fill_${w}x$h', w, h, c, NyxTheme.PANEL));
		outline = new FlxSprite(0, 0, NyxTheme.poly('nyx_line_${w}x$h', w, h, c, FlxColor.TRANSPARENT, FlxColor.WHITE, 2));
		bar = NyxTheme.rect(10, 10, 4, h - 20, FlxColor.WHITE);

		icon = new HealthIcon('face', false, false);
		title = NyxTheme.text(86, 8, w - 150, '', 26);
		sub = NyxTheme.text(86, h - 24, w - 150, '', 14, NyxTheme.DIM);
		badge = NyxTheme.text(w - 120, 8, 100, '', 14, NyxTheme.CYAN, RIGHT);

		hBox = NyxTheme.rect(0, 0, w, 32, FlxColor.WHITE);
		hLine = NyxTheme.rect(0, 0, w, 2, FlxColor.WHITE);
		hText = NyxTheme.text(14, 0, w - 28, '', 20, NyxTheme.TEXT);

		for (spr in [glow, fill, outline, bar])
			spr.scrollFactor.set();
		icon.scrollFactor.set();

		add(glow);
		add(fill);
		add(outline);
		add(bar);
		add(icon);
		add(title);
		add(sub);
		add(badge);
		add(hBox);
		add(hLine);
		add(hText);

		scrollFactor.set();
		visible = false;
	}

	public function bind(e:NyxEntry, index:Int):Void
	{
		entry = e;
		entryIndex = index;

		var isSong:Bool = e.kind == NyxEntry.SONG;
		for (spr in [fill, outline, bar, icon, title, sub, badge])
			spr.visible = isSong;
		hLine.visible = hText.visible = !isSong;
		hBox.visible = e.kind == NyxEntry.MOD;
		glow.visible = false;

		if (isSong)
		{
			title.text = e.label;
			title.size = e.label.length > 24 ? 18 : (e.label.length > 17 ? 22 : 26);
			var mixCount:Int = e.mixes.length;
			sub.text = e.weekLabel.toUpperCase() + (e.modLabel.length > 0 ? '  /  ' + e.modLabel.toUpperCase() : '');
			badge.text = mixCount > 0 ? '+$mixCount MIX' : '';

			Mods.currentModDirectory = e.folder;
			icon.changeIcon(e.icon, false);
			icon.scale.set(0.38, 0.38);
			icon.updateHitbox();
			icon.setPosition(x + 14, y + (panelH - icon.height) / 2);

			setAccent(e.color);
		}
		else
		{
			var mod:Bool = e.kind == NyxEntry.MOD;
			hText.text = mod ? e.label.toUpperCase() : '// ' + e.label.toUpperCase();
			hText.size = mod ? 24 : 16;
			hText.color = mod ? NyxTheme.TEXT : NyxTheme.DIM;
			hText.y = y + (mod ? 3 : 0);
			hBox.y = y;
			hLine.y = y + (mod ? 32 : 18);
			hLine.alpha = mod ? 1 : 0.35;
			hLine.scale.y = mod ? 2 : 1;
			var accent:FlxColor = mod ? NyxTheme.CYAN : NyxTheme.MAGENTA;
			hLine.color = accent;
			hBox.color = accent;
			hText.x = x + 14;
			hBox.x = hLine.x = x;
			hText.y = y + (mod ? 3 : -4);
		}
		applyFade();
	}

	function setAccent(c:FlxColor):Void
	{
		// keep the accent readable on the dark panel
		var accent:FlxColor = NyxTheme.mix(c, FlxColor.WHITE, 0.25);
		outline.color = accent;
		bar.color = accent;
		glow.color = accent;
		badge.color = accent;
	}

	public function setSelected(value:Bool):Void
	{
		if (entry == null || entry.kind != NyxEntry.SONG)
			return;
		if (isSelected == value && glow.visible == value)
			return;
		isSelected = value;
		glow.visible = value;
		fill.color = value ? 0xFFB8C8FF : FlxColor.WHITE;
		title.color = value ? FlxColor.WHITE : NyxTheme.TEXT;
		bar.scale.x = value ? 2 : 1;
	}

	public function setFade(f:Float):Void
	{
		if (Math.abs(f - fade) < 0.01)
			return;
		fade = f;
		applyFade();
	}

	function applyFade():Void
	{
		for (spr in [glow, fill, outline, bar, icon, title, sub, badge, hLine, hText])
			spr.alpha = fade;
		glow.alpha = fade * 0.9;
		hBox.alpha = fade * 0.2;
		if (entry != null && entry.kind == NyxEntry.WEEK)
			hLine.alpha = fade * 0.35;
	}

	public function unbind():Void
	{
		entryIndex = -1;
		entry = null;
		visible = false;
	}

	/** Screen-space hit test (the freeplay camera never scrolls). */
	public function hits(px:Float, py:Float):Bool
	{
		var h:Float = (entry != null && entry.kind == NyxEntry.SONG) ? panelH : 34;
		return visible && px >= x && px <= x + panelW && py >= y && py <= y + h;
	}
}
