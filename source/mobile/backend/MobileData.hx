package mobile.backend;

import flixel.util.FlxSave;

import mobile.objects.TouchButton;
import mobile.objects.VirtualPad;

enum ControlMode {
	HITBOX;
	LEFT_FULL;
	RIGHT_FULL;
	CUSTOM;
}

class MobileData
{
	public static var buildVersion:String = '1.1.0';
	public static var controlModes:Map<String, ControlMode> = [];
	public static var hitboxStyles:Array<String> = ['Normal', 'Gradient', 'Hidden'];
	public static var save:FlxSave;

	public static function load() {
		save = new FlxSave();
		save.bind('MobileData', CoolUtil.getSavePath());

		for (mode in ControlMode.createAll()) {
			controlModes.set(Std.string(mode), mode);
		}
	}

	public static function setControlColor(control:Dynamic, ?colors:Array<Array<FlxColor>>) {
		colors ??= PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel : ClientPrefs.data.arrowRGB;
		for (i => button in [control.buttonLeft, control.buttonDown, control.buttonUp, control.buttonRight, control.buttonExtra]) {
			var color:FlxColor;
			if (button == control.buttonExtra) color = 0xFFAAAAAA;
			else color = colors[i][0];
			button.color = color;
			button.updateColorTransform();
			if (button.label != null) {
				button.label.color = color;
				button.label.updateColorTransform();
			}
		}
	}

	public static function saveCustomPad(virtualPad:VirtualPad) {
		save.data.customPad = [];
		for (button in [virtualPad.buttonLeft, virtualPad.buttonDown, virtualPad.buttonUp, virtualPad.buttonRight, virtualPad.buttonExtra]) {
			save.data.customPad.push([button.x, button.y]);
		}
		// width of the screen when it was saved, so it can be adapted if the screen size changes (widescreen on/off)
		save.data.customPadWidth = FlxG.width;
		save.flush();
	}

	public static function loadCustomPad(virtualPad:VirtualPad) {
		if (save.data.customPad == null) resetCustomPad();

		// Buttons placed on the right half stay glued to the right edge when the width changes,
		// and the ones on the left half stay glued to the left edge.
		var savedWidth:Float = save.data.customPadWidth ?? FlxG.initialWidth;
		var widthDiff:Float = FlxG.width - savedWidth;

		for (i => button in [virtualPad.buttonLeft, virtualPad.buttonDown, virtualPad.buttonUp, virtualPad.buttonRight, virtualPad.buttonExtra]) {
			if (save.data.customPad[i] == null || save.data.customPad[i].length < 1) {
				save.data.customPad[i] = getDefaultPadPosition(i);
				save.flush();
			}
			button.x = save.data.customPad[i][0];
			if (widthDiff != 0 && button.x + button.width / 2 > savedWidth / 2) button.x += widthDiff;
			if (save.data.customPad[i][1] != null) button.y = save.data.customPad[i][1];
		}

		if (widthDiff != 0) {
			save.data.customPadWidth = FlxG.width;
			saveCustomPad(virtualPad); // keep the adapted positions
		}
	}

	public static function resetCustomPad() {
		// LEFT_FULL + EXTRA default position
		save.data.customPad = [for (i in 0...5) getDefaultPadPosition(i)];
		save.data.customPadWidth = FlxG.width;
		save.flush();
	}

	public static function getDefaultPadPosition(index:Int):Array<Float> {
		final notch:Float = FullScreenScaleMode.gameNotchSize.x; // 0 unless the device cutout was provided
		return switch(index) {
			case 0: [notch, FlxG.height - 220];
			case 1: [98 + notch, FlxG.height - 124];
			case 2: [98 + notch, FlxG.height - 315];
			case 3: [196 + notch, FlxG.height - 220];
			case 4: [FlxG.width - 225 - notch, FlxG.height - 215];
			default: [0, 0];
		}
	}
}