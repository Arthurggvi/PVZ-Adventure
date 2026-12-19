## 启动期语言策略与展示文本解析。只负责语言，不持有界面、字体、存档或玩法资源。
extends RefCounted

## 已发布中文版为源语言；默认原样返回原有文本。
const SOURCE_LOCALE := "zh_CN"
## 下一阶段英文目录使用的 Godot locale。
const ENGLISH_LOCALE := "en"
## 由离线校验工具生成；未生成正式译文时继续原文回退。
const ENGLISH_CATALOG := "res://resources/localization/en.po"
## 未完成的语言包只允许在开发环境显式启用，绝不进入发行资源。
const ENGLISH_PREVIEW_CATALOG := "res://tests/localization/english_preview.po"
const ENGLISH_PREVIEW_ARG := "--english-preview"
## 仅海外发行预设可声明此 feature；目前正式预设保持原样。
const ENGLISH_FEATURE := "locale_en"
## 可供开发预览使用的用户参数，位于 Godot 命令行的 -- 之后。
const LOCALE_ARG := "--game-locale="

## 当前发行语言，启动后固定；切换语言须重新启动，避免已创建的 UI 状态不一致。
var _locale: String = SOURCE_LOCALE
## 防止重复初始化导致运行中的展示语言改变。
var _initialized := false

## [param requested] 非空时供隔离测试指定语言；正常启动只读发行 feature 与用户参数。
func initialize(requested: String = "") -> void:
	if _initialized:
		return
	var selected: String = requested
	if selected.is_empty():
		selected = ENGLISH_LOCALE if OS.has_feature(ENGLISH_FEATURE) else SOURCE_LOCALE
		for argument: String in OS.get_cmdline_user_args():
			if argument.begins_with(LOCALE_ARG):
				selected = argument.trim_prefix(LOCALE_ARG)
				break
	_locale = ENGLISH_LOCALE if selected == ENGLISH_LOCALE else SOURCE_LOCALE
	_initialized = true
	# 中文路径不触发引擎 locale 变更、字体回退重选或场景重新排版。
	if _locale != SOURCE_LOCALE:
		TranslationServer.set_locale(_locale)
		var preview: bool = OS.is_debug_build() and ENGLISH_PREVIEW_ARG in OS.get_cmdline_user_args()
		install_catalog(ENGLISH_PREVIEW_CATALOG if preview else ENGLISH_CATALOG)

## 仅英文环境装载经过离线校验的静态语言资源，不联网或运行机器翻译。
## [param path] 为本地语言包，缺包时继续使用原文。
func install_catalog(path: String) -> bool:
	if _locale != ENGLISH_LOCALE or not ResourceLoader.exists(path):
		return false
	var resource := load(path) as Translation
	if resource == null or resource.locale != ENGLISH_LOCALE:
		push_warning("English localization catalog is invalid: " + path)
		return false
	TranslationServer.add_translation(resource)
	return true

## 返回启动时选定的发行语言，不依赖操作系统的默认语言。
func get_locale() -> String:
	return _locale

## [param key] 稳定文案 ID，[param source] 现有中文版的精确原文。
## 未收录、空译文或中文版始终返回原文，不向玩家暴露键名。
func text(key: String, source: String) -> String:
	if _locale == SOURCE_LOCALE or key.is_empty():
		return source
	var translated: String = str(TranslationServer.translate(StringName(key)))
	return source if translated.is_empty() or translated == key else translated

## [param values] 命名占位符对应的展示值。先翻译模板再格式化，允许不同语言调整语序。
func format_text(key: String, source: String, values: Dictionary) -> String:
	return text(key, source).format(values)

## [param source] 是包含当前数值的完整权威原文。效果文字变化时，旧译文必须失效。
static func revision_key(key: String, source: String) -> String:
	return key + "." + source.sha256_text()

## 不对旧的等级、伤害或冷却描述应用过时译文。中文版不计算哈希。
func revision_text(key: String, source: String) -> String:
	if _locale == SOURCE_LOCALE or source.is_empty():
		return source
	return text(revision_key(key, source), source)
