package substates;

import backend.NyxFreeplayData.NyxPlayable;

import objects.HealthIcon;
import objects.NyxTheme;

import flixel.graphics.FlxGraphic;

/**
 * Character picker of the Nyx Freeplay. Touch (tap / swipe) and keyboard / controller.
 * The first card is "DEFAULT" (the character of the chart).
 */
class NyxCharSelectSubState extends MusicBeatSubstate
{
	static inline var CARD_W:Int = 170;
	static inline var CARD_H:Int = 118;
	static inline var GAP:Int = 14;

	var items:Array<{name:String, label:String, icon:String}> = [];
	var cards:Array<FlxSpriteGroup> = [];
	var panels:Array<FlxSprite> = [];
	var onPick:String->Void;

	var cols:Int;
	var gridX:Float;
	var gridTop:Float = 74;
	var viewH:Float;
	var scroll:Float = 0;
	var maxScroll:Float = 0;
	var sel:Int = 0;
	var current:Int = 0;

	var normalG:FlxGraphic;
	var selectedG:FlxGraphic;

	var tDown:Bool = false;
	var tDrag:Bool = false;
	var tStartX:Float = 0;
	var tStartY:Float = 0;
	var tLastY:Float = 0;

	public function new(chars:Array<NyxPlayable>, currentName:String, onPick:String->Void)
	{
		super();
		this.onPick = onPick;

		items.push({name: null, label: 'DEFAULT', icon: 'face'});
		for (c in chars)
			items.push({name: c.name, label: c.name.toUpperCase(), icon: c.icon});

		for (i in 0...items.length)
			if (items[i].name == currentName) current = i;
		sel = current;
	}

	override function create()
	{
		super.create();

		var W:Float = FlxG.width;
		var H:Float = FlxG.height;
		var notch:Float = FullScreenScaleMode.gameNotchSize.x;
		viewH = H - gridTop - 16;

		var dim:FlxSprite = NyxTheme.rect(0, 0, Std.int(W), Std.int(H), 0xF2040610);
		add(dim);

		normalG = NyxTheme.poly('nyx_charcard_n', CARD_W, CARD_H, 22, NyxTheme.PANEL, 0xFF2B3B66, 2);
		selectedG = NyxTheme.poly('nyx_charcard_s', CARD_W, CARD_H, 22, NyxTheme.PANEL_LIGHT, NyxTheme.CYAN, 3);

		cols = Std.int(Math.max(2, Math.floor((W - 60 - notch * 2 + GAP) / (CARD_W + GAP))));
		gridX = (W - (cols * (CARD_W + GAP) - GAP)) / 2;

		for (i in 0...items.length)
		{
			var card:FlxSpriteGroup = new FlxSpriteGroup();
			card.scrollFactor.set();

			var panel:FlxSprite = new FlxSprite(0, 0, normalG);
			panel.scrollFactor.set();
			card.add(panel);
			panels.push(panel);

			var icon:HealthIcon = new HealthIcon(items[i].icon, false, false);
			icon.scale.set(0.55, 0.55);
			icon.updateHitbox();
			icon.setPosition(CARD_W / 2 - icon.width / 2, 12 + (66 - icon.height) / 2);
			card.add(icon);

			var label:FlxText = NyxTheme.text(4, CARD_H - 32, CARD_W - 8, items[i].label, items[i].label.length > 12 ? 14 : 20, i == current ? NyxTheme.CYAN : NyxTheme.TEXT, CENTER);
			card.add(label);

			cards.push(card);
			add(card);
		}

		var rows:Int = Math.ceil(items.length / cols);
		maxScroll = Math.max(0, rows * (CARD_H + GAP) - GAP - viewH);
		ensureVisible();
		layoutCards();
		refreshSelection();

		// header (covers the cards that scroll under it)
		add(NyxTheme.rect(0, 0, Std.int(W), Std.int(gridTop - 8), 0xFF050810));
		var line:FlxSprite = NyxTheme.rect(0, gridTop - 10, Std.int(W), 2, NyxTheme.CYAN);
		add(line);
		add(NyxTheme.text(70 + notch, 12, W - 140, 'SELECT CHARACTER', 38, NyxTheme.TEXT));
		var back:FlxSprite = NyxTheme.button(46, 40, 12 + notch, 12);
		add(back);
		add(NyxTheme.text(12 + notch, 16, 46, '<', 28, NyxTheme.TEXT, CENTER));
	}

	function layoutCards():Void
	{
		for (i in 0...cards.length)
		{
			var col:Int = i % cols;
			var row:Int = Std.int(i / cols);
			cards[i].setPosition(gridX + col * (CARD_W + GAP), gridTop + row * (CARD_H + GAP) - scroll);
		}
	}

	function refreshSelection():Void
	{
		for (i in 0...panels.length)
			panels[i].loadGraphic(i == sel ? selectedG : normalG);
	}

	function ensureVisible():Void
	{
		var row:Int = Std.int(sel / cols);
		var top:Float = row * (CARD_H + GAP);
		if (top < scroll) scroll = top;
		else if (top + CARD_H > scroll + viewH) scroll = top + CARD_H - viewH;
		scroll = FlxMath.bound(scroll, 0, maxScroll);
	}

	function move(delta:Int):Void
	{
		var next:Int = Std.int(FlxMath.bound(sel + delta, 0, items.length - 1));
		if (next == sel) return;
		sel = next;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		ensureVisible();
		layoutCards();
		refreshSelection();
	}

	function pick(index:Int):Void
	{
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
		if (onPick != null) onPick(items[index].name);
		close();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (controls.UI_LEFT_P) move(-1);
		if (controls.UI_RIGHT_P) move(1);
		if (controls.UI_UP_P) move(-cols);
		if (controls.UI_DOWN_P) move(cols);
		if (controls.ACCEPT) pick(sel);
		if (controls.BACK #if android || FlxG.android.justReleased.BACK #end)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
			return;
		}

		var inp = TouchUtil.input;
		if (TouchUtil.justPressed && inp != null)
		{
			tDown = true;
			tDrag = false;
			tStartX = inp.screenX;
			tStartY = inp.screenY;
			tLastY = tStartY;
		}

		if (tDown && TouchUtil.pressed && inp != null)
		{
			if (!tDrag && Math.abs(inp.screenY - tStartY) > 12)
				tDrag = true;
			if (tDrag)
			{
				scroll = FlxMath.bound(scroll - (inp.screenY - tLastY), 0, maxScroll);
				layoutCards();
			}
			tLastY = inp.screenY;
		}

		if (tDown && (TouchUtil.justReleased || !TouchUtil.pressed))
		{
			tDown = false;
			if (!tDrag) onTap(tStartX, tStartY);
			tDrag = false;
		}
	}

	function onTap(px:Float, py:Float):Void
	{
		// back button
		var notch:Float = FullScreenScaleMode.gameNotchSize.x;
		if (px >= 12 + notch && px <= 58 + notch && py >= 12 && py <= 52)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
			return;
		}

		if (py < gridTop - 8) return;

		for (i in 0...cards.length)
		{
			var c:FlxSpriteGroup = cards[i];
			if (px >= c.x && px <= c.x + CARD_W && py >= c.y && py <= c.y + CARD_H)
			{
				pick(i);
				return;
			}
		}
	}
}
