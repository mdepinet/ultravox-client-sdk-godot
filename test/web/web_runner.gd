extends Node
## Runs GUT inside a web export, where there's no command line or environment. The page URL
## provides the test directory (`?dir=res://test/integration`) and ULTRAVOX_API_KEY. Prints
## `GUT_WEB_RESULT tests=N failing=N pending=N` when done, for scripts/test_web.sh to parse.

const GutConfig := preload("res://addons/gut/gut_config.gd")
const GutRunner := preload("res://addons/gut/gui/GutRunner.tscn")


func _ready() -> void:
	OS.set_environment("ULTRAVOX_API_KEY", _url_param("ULTRAVOX_API_KEY"))
	var config := GutConfig.new()
	config.options.dirs = [_url_param("dir")]
	config.options.include_subdirs = true
	config.options.should_exit = false
	config.options.log_level = 1
	var runner := GutRunner.instantiate()
	runner.set_gut_config(config)
	add_child(runner)
	var gut = runner.get_gut()
	gut.end_run.connect(func() -> void:
		print("GUT_WEB_RESULT tests=%d failing=%d pending=%d" % [
			gut.get_test_count(), gut.get_fail_count(), gut.get_pending_count()
		])
	)
	runner.run_tests(false)


func _url_param(key: String) -> String:
	return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s') || ''" % key))
