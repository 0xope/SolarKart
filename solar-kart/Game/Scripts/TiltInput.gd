extends RefCounted

## TILT STEERING: how far the phone is turned, like a steering wheel, in degrees
## (+ = turned clockwise = steer right). Works in phone browsers (DeviceMotion, read
## through a small script in the page) and in the Android app (Input.get_gravity()).
##
## The math only uses gravity in the screen's plane: "up" leans sideways when the phone
## is turned. The forward/back angle (how you hold it) doesn't matter. Some browsers report
## gravity upside down (older iPhones); the sign of the "screen up" part fixes that.
## iPhones ask permission for motion sensors: the page asks on the player's next tap.

const _JS := """
(function () {
  if (window.__skTilt) return;
  var t = window.__skTilt = { angle: 0, ok: false, sign: 1, asked: false };
  function turnedDeg() {
    var a = (screen.orientation && typeof screen.orientation.angle === 'number') ? screen.orientation.angle : (window.orientation || 0);
    try { if (window.parent && window.parent.__skTurned) a += 90; } catch (e) {}
    return a;
  }
  function onMotion(e) {
    var g = e.accelerationIncludingGravity;
    if (!g || g.x === null || g.y === null) return;
    var a = turnedDeg() * Math.PI / 180;
    var r = g.x * Math.cos(a) - g.y * Math.sin(a);     // along the screen's right
    var u = g.x * Math.sin(a) + g.y * Math.cos(a);     // along the screen's up
    if (Math.abs(u) > 2) t.sign = u > 0 ? 1 : -1;
    t.angle = Math.atan2(-r * t.sign, Math.max(0.5, Math.abs(u))) * 180 / Math.PI;
    t.ok = true;
  }
  function listen() { window.addEventListener('devicemotion', onMotion); }
  var D = window.DeviceMotionEvent;
  if (D && typeof D.requestPermission === 'function') {
    // iPhone / iPad: permission must be asked inside a tap.
    var ask = function () {
      if (t.asked) return;
      t.asked = true;
      D.requestPermission().then(function (s) { if (s === 'granted') listen(); }).catch(function () { t.asked = false; });
    };
    document.addEventListener('touchend', ask, true);
    document.addEventListener('click', ask, true);
  } else {
    listen();
  }
})();
"""

static var _started := false
static var _js_tilt = null           # JavaScriptObject in the browser (untyped: other builds never touch the class)

## Phones and tablets only (desktops have no motion sensor worth using).
static func supported() -> bool:
	return GameSettings.is_phone()

static func start() -> void:
	if _started:
		return
	_started = true
	if OS.has_feature("web"):
		JavaScriptBridge.eval(_JS, true)
		_js_tilt = JavaScriptBridge.get_interface("__skTilt")

## Degrees the phone is turned (+ right), or null while the sensor hasn't answered.
static func angle_deg() -> Variant:
	if OS.has_feature("web"):
		if _js_tilt == null:
			_js_tilt = JavaScriptBridge.get_interface("__skTilt")
		if _js_tilt == null or not bool(_js_tilt.ok):
			return null
		return float(_js_tilt.angle)
	var g := Input.get_gravity()           # native app: gravity in device axes
	if g.length_squared() < 1.0:
		return null
	# Godot's Android code already turns the sensor axes to match the screen rotation,
	# so the screen's right / up are the plain x / y here.
	var ar := 0.0
	var up := -g                           # "up" = against gravity
	var r := up.x * cos(ar) - up.y * sin(ar)
	var u := up.x * sin(ar) + up.y * cos(ar)
	var s := 1.0 if u >= 0.0 else -1.0
	return rad_to_deg(atan2(-r * s, maxf(0.5, absf(u))))
