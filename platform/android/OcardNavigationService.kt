package com.hey966.membership_hub

import android.accessibilityservice.AccessibilityService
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
 * Opt-in pilot: navigates to a card only after a user taps one of three
 * supported brands in Membership Hub. No screenshots, persistence, networking,
 * barcode extraction, credential entry, payment, enrollment or redemption.
 */
class OcardNavigationService : AccessibilityService() {
    companion object {
        const val PACKAGE = "com.ocard"
        private val targets = mapOf(
            "ocard-relight" to listOf("睿亮手機配件"),
            "ocard-beingtop" to listOf("冰塔・BeingTop 職人雪花冰", "冰塔 BeingTop 職人雪花冰", "冰塔", "BeingTop"),
            "ocard-skylark" to listOf("雲雀國際")
        )
        private var instance: OcardNavigationService? = null
        fun connected(): Boolean = instance != null
        fun supports(id: String): Boolean = targets.containsKey(id)
        fun begin(id: String): Boolean {
            val names = targets[id] ?: return false
            val service = instance ?: return false
            service.startRequest(names)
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
    private var scrolled = 0
    private var navAttempts = 0
    private var backAttempts = 0
    private var topTabAttempts = 0
    private var memberTabPressed = false
    private var memberListConfirmed = false
    private val tick = object : Runnable {
        override fun run() {
            if (names.isEmpty()) return
            if (SystemClock.uptimeMillis() >= deadline) {
                finish("找不到指定會員卡，已停止自動操作")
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

    private fun startRequest(target: List<String>) {
        stopRequest()
        names = target
        deadline = SystemClock.uptimeMillis() + 18000
        nextAction = SystemClock.uptimeMillis() + 1000
        seenOcard = false
        searchOpened = false
        searchEntered = false
        clickAttempted = false
        scrolled = 0
        navAttempts = 0
        backAttempts = 0
        topTabAttempts = 0
        memberTabPressed = false
        memberListConfirmed = false
        handler.postDelayed(tick, 700)
    }
    private fun stopRequest() {
        handler.removeCallbacks(tick)
        names = emptyList()
        deadline = 0L
    }
    private fun finish(message: String) {
        stopRequest()
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }
    private fun norm(s: CharSequence?): String = s?.toString()?.lowercase(Locale.ROOT)
        ?.replace(Regex("[\\s・·．‧.\\-]+"), "") ?: ""
    private fun labelMatches(n: AccessibilityNodeInfo, labels: List<String>): Boolean {
        if (!n.isVisibleToUser || n.isPassword || n.packageName?.toString() != PACKAGE) return false
        return labels.any { val v = norm(it); v.isNotEmpty() && (norm(n.text) == v || norm(n.contentDescription) == v) }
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
    private fun click(node: AccessibilityNodeInfo): Boolean {
        var candidate: AccessibilityNodeInfo? = node
        repeat(4) {
            val n = candidate ?: return false
            if (n.packageName?.toString() != PACKAGE || n.isPassword || !n.isVisibleToUser) return false
            if (n.isClickable && n.isEnabled) {
                val bounds = Rect()
                n.getBoundsInScreen(bounds)
                if (bounds.height() <= 0 || bounds.width() <= 0 ||
                    bounds.height() > resources.displayMetrics.heightPixels * 0.65) return false
                return n.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            }
            candidate = n.parent
        }
        return false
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

    private fun step() {
        if (SystemClock.uptimeMillis() < nextAction) return
        val root = rootInActiveWindow ?: return
        if (root.packageName?.toString() != PACKAGE) {
            if (seenOcard) stopRequest()
            return
        }
        seenOcard = true
        val nodes = collect(root)
        val window = bounds(root)
        if (window.isEmpty) return
        fun has(vararg labels: String) = nodes.any { labelMatches(it, labels.toList()) }
        val cardPage = has("品牌資訊", "品牌信息") && has("品牌動態", "品牌动态") && has("點數", "点数")
        if (cardPage) {
            val titleMatches = nodes.any {
                labelMatches(it, names) && bounds(it).centerY() < window.top + window.height() / 4
            }
            if (titleMatches) {
                finish("已開啟指定會員卡")
                return
            }
            if (clickAttempted) {
                finish("會員卡名稱不符，已停止")
                return
            }
            if (backAttempts++ == 0) {
                // Only back from a positively recognized Ocard card-detail page.
                performGlobalAction(GLOBAL_ACTION_BACK)
                pause()
            }
            return
        }
        if (clickAttempted) return // Wait for a matching card-detail page, never tap another result.

        val tabs = headerTabs(nodes, window)
        val search = nodes.firstOrNull {
            labelMatches(it, listOf("搜尋", "搜索", "Search", "搜尋會員卡", "搜尋品牌")) &&
                bounds(it).centerY() < window.top + window.height() / 3
        }
        val wallContent = has("其他品牌", "Ocard 合作品牌", "合作品牌")
        val wallSelected = tabs?.let { selectedTab(it.wall, listOf(it.member, it.gifts)) } ?: false
        val giftsSelected = tabs?.let { selectedTab(it.gifts, listOf(it.member, it.wall)) } ?: false
        val memberSelected = tabs?.let { selectedTab(it.member, listOf(it.gifts, it.wall)) } ?: false

        // Never search, scroll or select brands on the public brand wall or gift tab.
        if (wallContent || wallSelected || giftsSelected) {
            memberListConfirmed = false
            searchOpened = false
            searchEntered = false
        }
        if (!memberListConfirmed && tabs != null) {
            // Some custom tab controls do not expose selected state.
            // After explicitly clicking the member tab, require the member-list search
            // control and no wall/gift selection before treating it as the card list.
            memberListConfirmed = !wallContent && !wallSelected && !giftsSelected &&
                (memberSelected || (memberTabPressed && search != null))
            if (!memberListConfirmed) {
                if (topTabAttempts >= 3) {
                    finish("無法確認已進入會員卡分頁，已停止")
                    return
                }
                topTabAttempts++
                if (click(tabs.member)) memberTabPressed = true
                pause(1200)
                return
            }
        }
        // Search results are trusted only if opened from a confirmed member list.
        if (memberListConfirmed && (tabs != null || (searchOpened && searchEntered))) {
            val matched = nodes.firstOrNull { labelMatches(it, names) && !it.isEditable }
            if (matched != null && click(matched)) {
                clickAttempted = true
                pause()
                return
            }
        }
        if (memberListConfirmed && tabs != null && !searchOpened) {
            if (search != null && click(search)) {
                searchOpened = true
                pause()
                return
            }
            if (scrolled < 8) {
                val scrollable = nodes.filter { it.isVisibleToUser && it.isScrollable }
                    .maxByOrNull {
                        val b = bounds(it)
                        b.height().toLong() * b.width()
                    }
                if (scrollable != null && scrollable.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)) {
                    scrolled++
                    pause(750)
                    return
                }
            }
        }
        if (memberListConfirmed && searchOpened && !searchEntered) {
            val field = nodes.firstOrNull {
                it.isVisibleToUser && it.isEditable && !it.isPassword &&
                (it.className?.toString()?.contains("EditText") == true)
            }
            if (field != null) {
                val args = Bundle().apply {
                    putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, names.first())
                }
                if (field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) {
                    searchEntered = true
                    pause()
                }
            }
            return
        }
        if (tabs == null && !searchOpened && navAttempts < 2) {
            // If the three top tabs cannot be identified, only use the bottom
            // member-card navigation in a recognizable Ocard navigation bar.
            if (!has("探索", "Rewards", "錢包", "我的")) return
            val tab = nodes.filter {
                labelMatches(it, listOf("會員卡", "会员卡")) &&
                    bounds(it).centerY() > window.top + window.height() * 3 / 4
            }.maxByOrNull { bounds(it).centerY() }
            if (tab != null && click(tab)) {
                memberListConfirmed = false
                navAttempts++
                pause()
            }
        }
    }
}
