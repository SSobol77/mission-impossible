# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-08: UI scale by screen size, safe-area math and the layout audit rules.
extends GdUnitTestSuite


func after_test() -> void:
	SafeArea.simulate(Vector4.ZERO)


func test_phone_scales_ui_so_touch_targets_reach_48_dp() -> void:
	for dp: float in [360.0, 411.0]:
		var factor: float = UiScale.factor_for(dp)
		assert_float(factor).is_greater(1.0)
		# A TOUCH_TARGET-tall control on a 1080-unit viewport shown dp tall, after scaling.
		var target_dp: float = UiKit.TOUCH_TARGET * factor * dp / 1080.0
		assert_float(target_dp).is_greater_equal(48.0)


func test_tablets_stay_unscaled_or_close() -> void:
	assert_float(UiScale.factor_for(800.0)).is_equal(1.0)
	assert_float(UiScale.factor_for(0.0)).is_equal(1.0)
	# 4:3 tablet: 1440-unit viewport, 768 dp tall -> slight scale-up keeps 48 dp targets.
	var tall: float = UiScale.base_viewport_height(Vector2(2048, 1536))
	assert_float(tall).is_equal_approx(1440.0, 0.01)
	var factor: float = UiScale.factor_for(768.0, tall)
	assert_float(UiKit.TOUCH_TARGET * factor * 768.0 / tall).is_greater_equal(48.0)


func test_factor_is_capped() -> void:
	assert_float(UiScale.factor_for(100.0)).is_equal(UiScale.MAX_FACTOR)


func test_wide_windows_keep_base_height() -> void:
	assert_float(UiScale.base_viewport_height(Vector2(2400, 1080))).is_equal(1080.0)
	assert_float(UiScale.base_viewport_height(Vector2.ZERO)).is_equal(1080.0)


func test_safe_insets_of_cutout() -> void:
	var insets: Vector4 = SafeArea.insets_of(Rect2i(0, 0, 2340, 1080), Rect2i(110, 0, 2230, 1040))
	assert_that(insets).is_equal(Vector4(110, 0, 0, 40))
	var vp: Vector4 = SafeArea.to_viewport(insets, Vector2(2340, 1080), Vector2(1170, 540))
	assert_that(vp).is_equal(Vector4(55, 0, 0, 20))


func test_simulated_cutout_shrinks_safe_rect_and_notifies() -> void:
	var monitor: Array[int] = [0]
	var count: Callable = func() -> void: monitor[0] += 1
	SafeArea.notifier().insets_changed.connect(count)
	SafeArea.simulate(Vector4(100, 0, 0, 0))
	var safe: Rect2 = SafeArea.rect_in(Vector2(1000, 500), Vector2(2000, 1000))
	assert_that(safe).is_equal(Rect2(50, 0, 950, 500))
	assert_int(monitor[0]).is_equal(1)
	SafeArea.notifier().insets_changed.disconnect(count)


func test_audit_flags_small_offscreen_unsafe_and_overlapping_targets() -> void:
	var root: Control = auto_free(Control.new())
	root.size = Vector2(1000, 500)
	var ok: Button = _button(root, "Ok", Rect2(100, 100, 200, 100))
	var tiny: Button = _button(root, "Tiny", Rect2(400, 100, 40, 40))
	var outside: Button = _button(root, "Out", Rect2(950, 300, 100, 100))
	var cut: Button = _button(root, "Cut", Rect2(10, 300, 100, 100))
	var over: Button = _button(root, "Over", Rect2(150, 150, 100, 100))
	assert_object(ok).is_not_null()
	assert_object(tiny).is_not_null()
	assert_object(outside).is_not_null()
	assert_object(cut).is_not_null()
	assert_object(over).is_not_null()
	var report: LayoutAudit.Report = LayoutAudit.audit(root, Rect2(0, 0, 1000, 500), Rect2(50, 0, 950, 500), 1.5)
	var text: String = "\n".join(report.issues)
	assert_str(text).contains("small Tiny")
	assert_str(text).contains("offscreen Out")
	assert_str(text).contains("unsafe Cut")
	assert_str(text).contains("overlap Ok 'Ok' Over 'Over'")
	assert_str(text).not_contains("small Ok")
	assert_int(report.interactive).is_equal(5)


func test_audit_ignores_hidden_progress_bars_and_scroll_content() -> void:
	var root: Control = auto_free(Control.new())
	root.size = Vector2(1000, 500)
	var hidden: Button = _button(root, "Hidden", Rect2(-500, 0, 10, 10))
	hidden.visible = false
	var bar: ProgressBar = ProgressBar.new()
	root.add_child(bar)
	bar.position = Vector2(10, 10)
	bar.size = Vector2(300, 10)
	var scroll: ScrollContainer = ScrollContainer.new()
	root.add_child(scroll)
	scroll.position = Vector2(0, 0)
	scroll.size = Vector2(500, 400)
	var inner: Button = Button.new()
	inner.text = "Deep"
	scroll.add_child(inner)
	inner.position = Vector2(0, 900)
	inner.size = Vector2(200, 100)
	var report: LayoutAudit.Report = LayoutAudit.audit(root, Rect2(0, 0, 1000, 500), Rect2(0, 0, 1000, 500), 1.0)
	assert_bool(report.passed()).is_true()


func test_hangar_compact_below_width() -> void:
	assert_bool(HangarScreen.is_compact(1200.0)).is_true()
	assert_bool(HangarScreen.is_compact(1920.0)).is_false()


func _button(parent: Control, text: String, rect: Rect2) -> Button:
	var b: Button = Button.new()
	b.name = text
	b.text = text
	parent.add_child(b)
	b.position = rect.position
	b.size = rect.size
	return b


func test_audit_ignores_targets_scrolled_out_of_view() -> void:
	var root: Control = auto_free(Control.new())
	add_child(root)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size = Vector2(300, 100)
	root.add_child(scroll)
	var hidden: Button = Button.new()
	hidden.custom_minimum_size = Vector2(200, 400)
	scroll.add_child(hidden)
	var below: Button = Button.new()
	below.position = Vector2(0, 150)
	below.size = Vector2(200, 100)
	root.add_child(below)
	await await_idle_frame()
	var screen: Rect2 = Rect2(0, 0, 1000, 600)
	assert_array(LayoutAudit.audit(root, screen, screen, 1.0).issues).is_empty()
	below.position = Vector2(0, 50)
	assert_int(LayoutAudit.audit(root, screen, screen, 1.0).issues.size()).is_equal(1)


func test_audit_reports_a_word_that_breaks_inside_a_button() -> void:
	var button: Button = auto_free(Button.new())
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.text = "Присоединиться"
	add_child(button)
	button.size = Vector2(60, 60)
	assert_str(LayoutAudit.broken_word(button)).is_equal("Присоединиться")
	button.size = Vector2(400, 60)
	assert_str(LayoutAudit.broken_word(button)).is_empty()
	button.text = "加入游戏加入游戏加入游戏"
	button.size = Vector2(60, 60)
	assert_str(LayoutAudit.broken_word(button)).is_empty()
