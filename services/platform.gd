class_name Platform
extends Node
## Tarayıcı tarafıyla köprü: hesap, bulut kaydı, reklam (web/platform.js).
## Web dışında hiçbir şey yapmaz; Android ve iOS sürümünde aynı işlevler buraya eklenir.

signal account_changed(available: bool, name: String)
signal cloud_loaded(json: String)
signal reward_ready(ready: bool)
signal rewarded
signal ad_running(running: bool)
signal break_done
signal test_mode # adreste ?deneme var: sahte reklam ve satın alma

var _js: JavaScriptObject = null
var _callback: JavaScriptObject = null


func _ready() -> void:
	if not OS.has_feature("web"):
		return
	_js = JavaScriptBridge.get_interface("Oyun")
	if _js != null:
		_callback = JavaScriptBridge.create_callback(_on_message)
		_js.start(_callback)


func _on_message(args: Array) -> void:
	var data: String = str(args[1])
	match str(args[0]):
		"account": account_changed.emit(data != "off", "" if data == "off" else data)
		"cloud": cloud_loaded.emit(data)
		"reward_ready": reward_ready.emit(data == "1")
		"rewarded": rewarded.emit()
		"ad": ad_running.emit(data == "1")
		"break_done": break_done.emit()
		"test": test_mode.emit()


func open_account() -> void:
	if _js != null:
		_js.openAccount()


func has_info() -> bool:
	return _js != null


## Hakkımızda, iletişim ve yasal sayfaların bağlantıları.
func open_info() -> void:
	if _js != null:
		_js.openInfo()


func save(json: String) -> void:
	if _js != null:
		_js.save(json)


func ask_reward() -> void:
	if _js != null:
		_js.askReward()


func show_reward() -> void:
	if _js != null:
		_js.showReward()


## Haritalar arasında reklam verir; reklam olsa da olmasa da break_done gelir.
func map_break() -> void:
	if _js != null:
		_js.mapBreak()
	else:
		break_done.emit.call_deferred()


## Menüde alt boşluğa banner koyar. free: ekranın altında boş kalan oran; sığmazsa gösterilmez.
func banner(on: bool, free: float = 0.0) -> void:
	if _js != null:
		_js.banner(on, free)
