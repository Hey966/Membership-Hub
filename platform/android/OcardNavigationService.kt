package com.hey966.membership_hub

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.net.Uri
import android.graphics.Path
import android.graphics.Rect
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
import java.util.ArrayDeque
import java.util.Locale

/**
 * Opt-in navigation: operates only after a user selects an Ocard member
 * in Membership Hub. No screenshots, persistence, networking,
 * barcode extraction, credential entry, payment, enrollment or redemption.
 */
class OcardNavigationService : AccessibilityService() {
    companion object {
        const val PACKAGE = "com.ocard"
        private var instance: OcardNavigationService? = null
        private var lastStatus = "尚未執行"
        fun diagnostic(): String {
            val service = instance ?: return "無障礙服務未連接；上次：$lastStatus"
            val enabled = service.serviceInfo.capabilities and android.accessibilityservice.AccessibilityServiceInfo.CAPABILITY_CAN_PERFORM_GESTURES != 0
            return (if (enabled) "服務已連接，手勢能力可用" else "服務已連接，但手勢能力未生效") + "\n上次：" + lastStatus
        }
        fun gesturesReady(): Boolean {
            val service = instance ?: return false
            return service.serviceInfo.capabilities and android.accessibilityservice.AccessibilityServiceInfo.CAPABILITY_CAN_PERFORM_GESTURES != 0
        }
        fun connected(): Boolean = instance != null
        fun validNames(values: List<String>): Boolean =
            values.isNotEmpty() && values.size <= 8 &&
                values.all { it.isNotBlank() && it.length <= 100 && it.none { c -> c.isISOControl() } }
        fun validJoinUrl(value: String): Boolean = try {
            val u = Uri.parse(value)
            u.scheme == "https" && u.host == "ocard.co" && u.userInfo == null &&
                u.port == -1 && u.fragment == null &&
                Regex("^/W/[A-Za-z0-9]+$").matches(u.path ?: "") &&
                u.getQueryParameters("m") == listOf("invite_page")
        } catch (_: Exception) { false }
        fun begin(values: List<String>, joinUrl: String, joinOnly: Boolean): Boolean {
            if (!validNames(values) || (joinUrl.isNotEmpty() && !validJoinUrl(joinUrl))) return false
            val service = instance ?: return false
            service.startRequest(values.map { it.trim() }.distinct(), joinUrl, joinOnly)
            return true
        }
        fun cancel() { instance?.stopRequest() }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var names: List<String> = emptyList()
    private var deadline = 0L
    private var nextAction = 0L
    private var seenOcard = false
    private var searchOpened = false
    private var searchEntered = false
    private var clickAttempted = false
    private var cardTapAttempts = 0
    private var scrolled = 0
    private var navAttempts = 0
    private var backAttempts = 0
    private var memberTabPressed = false
    private var memberListConfirmed = false
    private var gesturePending = false
    private var joinUrl = ""
    private var joining = false
    private var wallAttempted = false
    private var searchBackAttempted = false
    private var searchEnteredAt = 0L
    private val tick = object : Runnable {
        override fun run() {
            if (names.isEmpty()) return
            if (SystemClock.uptimeMillis() >= deadline) {
                if (!joining && !clickAttempted && memberListConfirmed && seenOcard &&
                    rootInActiveWindow?.packageName?.toString() == PACKAGE) {
                    beginJoinFallback()
                    if (names.isNotEmpty()) handler.postDelayed(this, 400)
                    return
                }
                finish("逾時停止：$lastStatus")
                return
            }
            try { step() } catch (_: Exception) {
                finish("無法辨識 Ocard 介面，已停止")
                return
            }
            if (names.isNotEmpty()) handler.postDelayed(this, 400)
        }
    }

    override fun onServiceConnected() { super.onServiceConnected(); instance = this }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) { /* bounded polling only after explicit request */ }
    override fun onInterrupt() { stopRequest() }
    override fun onUnbind(intent: android.content.Intent?): Boolean {
        stopRequest()
        if (instance === this) instance = null
        return super.onUnbind(intent)
    }
    override fun onDestroy() {
        stopRequest()
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun startRequest(target: List<String>, url: String, joinOnly: Boolean) {
        stopRequest()
        names = target
        joinUrl = url
        joining = joinOnly
        wallAttempted = false
        searchBackAttempted = false
        searchEnteredAt = 0L
        lastStatus = "等待 Ocard 開啟"
        deadline = SystemClock.uptimeMillis() + 18000
        nextAction = SystemClock.uptimeMillis() + 1000
        seenOcard = false
        searchOpened = false
        searchEntered = false
        clickAttempted = false
        cardTapAttempts = 0
        scrolled = 0
        navAttempts = 0
        backAttempts = 0
        memberTabPressed = false
        memberListConfirmed = false
        gesturePending = false
        handler.postDelayed(tick, 700)
    }
    private fun stopRequest() {
        handler.removeCallbacks(tick)
        names = emptyList()
        joinUrl = ""
        joining = false
        deadline = 0L
        gesturePending = false
    }
    private fun finish(message: String) {
        lastStatus = message
        stopRequest()
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }
    // A missing card is not proof of non-membership (it may be hidden).
    // Only navigate to a public invitation page, never submit an application.
    private fun beginJoinFallback() {
        if (joining || clickAttempted || rootInActiveWindow?.packageName?.toString() != PACKAGE) {
            finish("無法確認會員卡，已停止")
            return
        }
        joining = true
        deadline = SystemClock.uptimeMillis() + 10000
        lastStatus = "未找到會員卡，改查入會入口"
        if (joinUrl.isNotEmpty() && validJoinUrl(joinUrl)) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(joinUrl)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                finish("未找到會員卡，已請求開啟官方入會頁")
                return
            } catch (_: Exception) {
                lastStatus = "官方入會連結無法開啟，改查品牌牆"
            }
        }
        pause(250)
    }
    private fun norm(s: CharSequence?): String = s?.toString()?.lowercase(Locale.ROOT)
        ?.replace(Regex("[\\s・·．‧.\\-]+"), "") ?: ""
    private fun labelMatches(n: AccessibilityNodeInfo, labels: List<String>): Boolean {
        if (!n.isVisibleToUser || n.isPassword || n.packageName?.toString() != PACKAGE) return false
        return labels.any { val v = norm(it); v.isNotEmpty() && (norm(n.text) == v || norm(n.contentDescription) == v) }
    }
    // Ocard may expose a card as one accessibility node with a brand label
    // and additional lines. Only match the requested public brand name,
    // not a fuzzy match or an arbitrary card position.
    private fun brandMatches(n: AccessibilityNodeInfo, labels: List<String>): Boolean {
        if (!n.isVisibleToUser || n.isPassword || n.isEditable || n.packageName?.toString() != PACKAGE) return false
        val clean: (CharSequence?) -> String = { value ->
            norm(value?.toString()?.replace(Regex("[\\u200B-\\u200D\\uFEFF]"), ""))
        }
        val wanted = labels.map { clean(it) }.filter { it.isNotEmpty() }
        return listOf(n.text, n.contentDescription).any { raw ->
            if (raw == null) false else {
                val value = raw.toString()
                val lines = value.split(Regex("[\\n\\r|]+")).map { clean(it) }
                val whole = clean(value)
                wanted.any { name ->
                    whole == name || lines.any { it == name } ||
                        (name.length >= 5 && (whole.startsWith(name + "點數") ||
                            whole.startsWith(name + "會員") || whole.startsWith(name + "一般會員")))
                }
            }
        }
    }

    private fun collect(root: AccessibilityNodeInfo): List<AccessibilityNodeInfo> {
        val result = ArrayList<AccessibilityNodeInfo>()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        while (queue.isNotEmpty() && result.size < 500) {
            val node = queue.removeFirst()
            if (node.packageName?.toString() != PACKAGE || node.isPassword) continue
            result.add(node)
            for (i in 0 until node.childCount) node.getChild(i)?.let { queue.add(it) }
        }
        return result
    }
    // Use the exact visible label bounds, never a clickable ancestor that
    // might actually be the neighboring tab or the entire horizontal pager.
    private fun tap(node: AccessibilityNodeInfo, window: Rect): Boolean {
        if (gesturePending || node.packageName?.toString() != PACKAGE || node.isPassword ||
            !node.isVisibleToUser || !node.isEnabled) return false
        val b = bounds(node)
        if (b.isEmpty || !window.contains(b) || b.width() > window.width() * 3 / 4 ||
            b.height() > window.height() / 3) return false
        return gesture(b.exactCenterX(), b.exactCenterY(), b.exactCenterX(), b.exactCenterY(), 80)
    }
    private fun gesture(x1: Float, y1: Float, x2: Float, y2: Float, duration: Long): Boolean {
        if (gesturePending || names.isEmpty() || rootInActiveWindow?.packageName?.toString() != PACKAGE) return false
        val path = Path().apply { moveTo(x1, y1); if (x1 != x2 || y1 != y2) lineTo(x2, y2) }
        val request = GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(path, 0, duration)).build()
        gesturePending = true
        val accepted = dispatchGesture(request, object : GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription?) {
                gesturePending = false
            }
            override fun onCancelled(gestureDescription: GestureDescription?) {
                gesturePending = false
                if (names.isNotEmpty()) finish("操作已取消")
            }
        }, handler)
        if (!accepted) gesturePending = false
        return accepted
    }
    private fun verticalScroll(window: Rect, tabs: HeaderTabs): Boolean {
        // Explicitly vertical movement confined below the header and above bottom navigation.
        val top = maxOf(bounds(tabs.member).bottom, bounds(tabs.gifts).bottom, bounds(tabs.wall).bottom)
        val bottom = window.top + (window.height() * 0.82).toInt()
        val available = bottom - top
        if (available < window.height() / 3) return false
        val x = window.exactCenterX()
        return gesture(x, top + available * 0.85f, x, top + available * 0.20f, 420)
    }
    private fun pause(ms: Long = 1100) { nextAction = SystemClock.uptimeMillis() + ms }
    private fun bounds(n: AccessibilityNodeInfo): Rect =
        Rect().also { n.getBoundsInScreen(it) }

    // The top tab and the bottom navigation both say 會員卡.
    // Identify the top tab by its alignment with 禮物券 and 品牌牆.
    private data class HeaderTabs(
        val member: AccessibilityNodeInfo,
        val gifts: AccessibilityNodeInfo,
        val wall: AccessibilityNodeInfo
    )
    private fun headerTabs(nodes: List<AccessibilityNodeInfo>, window: Rect): HeaderTabs? {
        val member = nodes.filter { labelMatches(it, listOf("會員卡", "会员卡")) }
        val gifts = nodes.filter { labelMatches(it, listOf("禮物券", "礼物券")) }
        val wall = nodes.filter { labelMatches(it, listOf("品牌牆", "品牌墙")) }
        val tolerance = (32 * resources.displayMetrics.density).toInt()
        for (w in wall) {
            val wb = bounds(w)
            if (wb.isEmpty || wb.centerY() > window.top + window.height() / 3) continue
            for (g in gifts) {
                val gb = bounds(g)
                if (gb.isEmpty || kotlin.math.abs(gb.centerY() - wb.centerY()) > tolerance ||
                    gb.centerX() >= wb.centerX()) continue
                for (m in member) {
                    val mb = bounds(m)
                    if (!mb.isEmpty && mb.centerX() < gb.centerX() &&
                        kotlin.math.abs(mb.centerY() - wb.centerY()) <= tolerance) {
                        return HeaderTabs(m, g, w)
                    }
                }
            }
        }
        return null
    }

    // Selection can be attached to a text node or its clickable parent.
    // Never accept a selected parent shared by more than one tab.
    private fun selectedTab(node: AccessibilityNodeInfo, other: List<AccessibilityNodeInfo>): Boolean {
        var candidate: AccessibilityNodeInfo? = node
        repeat(3) {
            val n = candidate ?: return false
            if (n.packageName?.toString() != PACKAGE || !n.isVisibleToUser) return false
            val b = bounds(n)
            if (b.isEmpty || other.any { val r = bounds(it); b.contains(r.centerX(), r.centerY()) }) return false
            if (n.isSelected || (n.isCheckable && n.isChecked)) return true
            candidate = n.parent
        }
        return false
    }

    // Prefer the semantic click for the bottom navigation, but only within
    // the individual member-card slot. Never click a shared navigation parent.
    private fun bottomMemberClick(node: AccessibilityNodeInfo, window: Rect): Boolean {
        var candidate: AccessibilityNodeInfo? = node
        repeat(4) {
            val n = candidate ?: return@repeat
            val b = bounds(n)
            if (n.packageName?.toString() != PACKAGE || n.isPassword || !n.isVisibleToUser ||
                b.isEmpty || b.width() > window.width() / 4 ||
                b.height() > window.height() / 5 ||
                b.centerX() < window.left + window.width() * 3 / 5 ||
                b.centerX() > window.left + window.width() * 4 / 5 ||
                b.centerY() < window.top + window.height() * 3 / 4) return@repeat
            if (n.isClickable && n.isEnabled && n.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
            candidate = n.parent
        }
        return tap(node, window)
    }
    // Click only a bounded, visible card containing the identified brand label.
    // Full-width card nodes are valid; full-screen pagers and list containers are not.
    private fun clickBrand(node: AccessibilityNodeInfo, window: Rect, headerBottom: Int, semantic: Boolean): Boolean {
        val label = bounds(node)
        val safeBottom = window.top + window.height() * 86 / 100
        if (label.isEmpty || label.centerY() <= headerBottom || label.centerY() >= safeBottom) return false
        var candidate: AccessibilityNodeInfo? = node
        var card: Rect? = null
        for (i in 0..4) {
            val n = candidate ?: break
            val b = bounds(n)
            if (n.packageName?.toString() != PACKAGE || n.isPassword || !n.isVisibleToUser ||
                b.isEmpty || b.height() > window.height() * 35 / 100 ||
                !b.contains(label.centerX(), label.centerY())) break
            if (b.top >= headerBottom && b.bottom <= safeBottom && n.isEnabled) {
                if (semantic && n.isClickable && n.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
                if (b.width() >= window.width() * 55 / 100 && b.height() >= window.height() / 12) card = b
            }
            candidate = n.parent
        }
        val target = card ?: label
        if (!window.contains(target) || target.centerY() <= headerBottom || target.centerY() >= safeBottom) return false
        return gesture(target.exactCenterX(), target.exactCenterY(), target.exactCenterX(), target.exactCenterY(), 100)
    }

    private fun step() {
        if (gesturePending || SystemClock.uptimeMillis() < nextAction) return
        val root = rootInActiveWindow ?: run { lastStatus = "等待可辨識畫面"; return }
        if (root.packageName?.toString() != PACKAGE) {
            if (seenOcard) { finish("Ocard 已離開前景，停止操作") }
            return
        }
        seenOcard = true
        val nodes = collect(root)
        val window = bounds(root)
        if (window.isEmpty) { lastStatus = "畫面範圍無效"; return }
        fun has(vararg labels: String) = nodes.any { labelMatches(it, labels.toList()) }
        val cardPage = has("品牌資訊", "品牌信息") && has("品牌動態", "品牌动态") && has("點數", "点数")
        if (cardPage && !joining) {
            val titleMatches = nodes.any {
                brandMatches(it, names) && bounds(it).centerY() < window.top + window.height() / 4
            }
            if (titleMatches) { finish("已開啟指定會員卡"); return }
            if (clickAttempted) { finish("會員卡名稱不符，已停止"); return }
            if (backAttempts++ == 0) {
                performGlobalAction(GLOBAL_ACTION_BACK)
                pause()
            }
            return
        }

        val tabs = headerTabs(nodes, window)
        val search = nodes.firstOrNull {
            it.isVisibleToUser && !it.isEditable && !it.isPassword &&
                (labelMatches(it, listOf("搜尋", "搜索", "Search", "搜尋會員卡", "搜尋品牌")) ||
                    it.viewIdResourceName?.substringAfterLast('/')?.lowercase(Locale.ROOT)?.let { id ->
                        id in setOf("search", "search_button", "btn_search", "iv_search", "action_search", "icon_search")
                    } == true) &&
                bounds(it).centerY() < window.top + window.height() / 4 &&
                bounds(it).centerX() > window.left + window.width() * 3 / 4
        }
        val wallContent = has("其他品牌", "Ocard 合作品牌", "合作品牌")
        val wallSelected = tabs?.let { selectedTab(it.wall, listOf(it.member, it.gifts)) } ?: false
        val giftsSelected = tabs?.let { selectedTab(it.gifts, listOf(it.member, it.wall)) } ?: false
        val memberSelected = tabs?.let { selectedTab(it.member, listOf(it.gifts, it.wall)) } ?: false

        if (joining) {
            // For brands without a confirmed invitation URL, open the public
            // brand wall only. Clicking a pending invitation may itself enroll
            // the user, so do not click any brand or join/accept button here.
            if (joinUrl.isNotEmpty() && validJoinUrl(joinUrl) && !wallAttempted && !searchBackAttempted && lastStatus == "等待 Ocard 開啟") {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(joinUrl)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    finish("已請求開啟官方入會頁")
                    return
                } catch (_: Exception) { lastStatus = "改查品牌牆" }
            }
            if (wallSelected || wallContent || (wallAttempted && has("尚未接受邀請", "尚未接受的邀請"))) {
                finish("已開啟品牌牆，請確認品牌並自行加入或取消隱藏")
                return
            }
            if (tabs != null) {
                if (wallAttempted) {
                    lastStatus = "等待品牌牆載入"
                    return
                }
                wallAttempted = true
                if (tap(tabs.wall, window)) pause(1600)
                else finish("無法定位品牌牆，請手動前往 Ocard 入會")
                return
            }
            if (searchOpened && !searchBackAttempted) {
                // Return only from the search screen opened by this request.
                val searchField = nodes.any { it.isVisibleToUser && it.isEditable && !it.isPassword &&
                    bounds(it).centerY() < window.top + window.height() / 3 }
                if (searchField) {
                    searchBackAttempted = true
                    performGlobalAction(GLOBAL_ACTION_BACK)
                    pause(1400)
                    return
                }
            }
            // A manually requested brand-wall route may start on Explore.
            if (navAttempts == 0) {
                val tab = nodes.filter {
                    labelMatches(it, listOf("會員卡", "会员卡")) &&
                        bounds(it).centerY() > window.top + window.height() * 3 / 4 &&
                        bounds(it).centerX() > window.left + window.width() * 3 / 5 &&
                        bounds(it).centerX() < window.left + window.width() * 4 / 5
                }.maxByOrNull { bounds(it).centerY() }
                if (tab != null) {
                    navAttempts++
                    if (bottomMemberClick(tab, window)) pause(1500)
                    else finish("無法開啟會員卡列表")
                    return
                }
            }
            return
        }

        if (tabs != null) {
            if (!clickAttempted) lastStatus = "已辨識上方分頁"
            // Reconfirm on every screen, never retain a stale member-page flag.
            memberListConfirmed = !wallContent && !wallSelected && !giftsSelected &&
                (memberSelected || search != null)
            if (!memberListConfirmed) {
                if (memberTabPressed || searchOpened || scrolled > 0) {
                    finish("未能確認會員卡分頁，已停止以避免反覆切換")
                    return
                }
                memberTabPressed = true
                lastStatus = "切換上方會員卡分頁"
                if (!tap(tabs.member, window)) {
                    finish("無法定位會員卡分頁，已停止")
                    return
                }
                pause(1600)
                return
            }
        } else if (wallContent) {
            finish("目前不是會員卡列表，已停止")
            return
        }
        if (memberListConfirmed && (tabs != null || (searchOpened && searchEntered))) {
            val headerBottom = tabs?.let { maxOf(bounds(it.member).bottom, bounds(it.gifts).bottom, bounds(it.wall).bottom) }
                ?: window.top + window.height() / 12
            val matched = nodes.filter {
                brandMatches(it, names) &&
                    bounds(it).centerY() > headerBottom &&
                    bounds(it).centerY() < window.top + window.height() * 85 / 100 &&
                    bounds(it).height() <= window.height() * 35 / 100
            }.minByOrNull { val b = bounds(it); b.width().toLong() * b.height() }
            if (matched != null) {
                if (cardTapAttempts >= 2) {
                    finish("已找到指定品牌，但兩次點擊後仍停留在會員列表")
                    return
                }
                cardTapAttempts++
                lastStatus = if (cardTapAttempts == 1) "找到指定品牌，嘗試點擊會員卡" else "仍在同一會員列表，嘗試卡片中心點擊"
                if (clickBrand(matched, window, headerBottom, cardTapAttempts == 1)) {
                    clickAttempted = true
                    pause(2000)
                } else finish("找到指定品牌，但無法安全點擊卡片")
                return
            }
        }
        if (clickAttempted) {
            lastStatus = "已點擊品牌，等待確認會員卡頁面"
            return
        }
        if (memberListConfirmed && tabs != null && !searchOpened) {
            // Prefer exact search icon; if it is inaccessible, scroll strictly vertically.
            if (search != null && tap(search, window)) {
                searchOpened = true
                lastStatus = "已點擊會員卡搜尋"
                pause(1400)
                return
            }
            if (scrolled < 6 && verticalScroll(window, tabs)) {
                scrolled++
                lastStatus = "垂直查找會員卡"
                pause(1000)
                return
            }
            beginJoinFallback()
            return
        }
        if (memberListConfirmed && searchOpened && searchEntered &&
            searchEnteredAt > 0 && SystemClock.uptimeMillis() - searchEnteredAt >= 4500 &&
            !clickAttempted) {
            val searchFieldVisible = nodes.any { it.isVisibleToUser && it.isEditable && !it.isPassword &&
                bounds(it).centerY() < window.top + window.height() / 3 }
            val noResults = has("查無資料", "查無結果", "沒有搜尋結果", "找不到符合的會員卡", "沒有符合的結果")
            if (searchFieldVisible || noResults) {
                beginJoinFallback()
                return
            }
        }
        if (memberListConfirmed && searchOpened && !searchEntered) {
            lastStatus = "等待會員卡搜尋欄"
            val field = nodes.firstOrNull {
                it.isVisibleToUser && it.isEditable && !it.isPassword &&
                it.className?.toString()?.contains("EditText") == true &&
                bounds(it).centerY() < window.top + window.height() / 3
            }
            if (field != null) {
                val args = Bundle().apply {
                    putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, names.first())
                }
                if (field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) {
                    searchEntered = true
                    searchEnteredAt = SystemClock.uptimeMillis()
                    lastStatus = "已輸入品牌，等待搜尋結果"
                    pause()
                }
            }
            return
        }
        if (tabs == null && !searchOpened && !memberListConfirmed) {
            if (navAttempts > 0) {
                lastStatus = "已點擊底部會員卡，等待上方會員卡分頁"
                return
            }
            // Do not require a specific accessibility representation of every tab.
            // Match the visible member label in its individual bottom navigation slot.
            val tab = nodes.filter {
                labelMatches(it, listOf("會員卡", "会员卡")) &&
                    bounds(it).centerY() > window.top + window.height() * 3 / 4 &&
                    bounds(it).centerX() > window.left + window.width() * 3 / 5 &&
                    bounds(it).centerX() < window.left + window.width() * 4 / 5
            }.maxByOrNull { bounds(it).centerY() }
            if (tab != null) {
                navAttempts++
                lastStatus = "已定位底部會員卡按鈕"
                if (!bottomMemberClick(tab, window)) finish("底部會員卡按鈕無法點擊")
                else pause(1800)
                return
            }
            lastStatus = "未辨識到底部會員卡按鈕"
        }
    }
}
