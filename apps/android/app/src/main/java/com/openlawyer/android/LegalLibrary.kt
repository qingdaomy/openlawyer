package com.openlawyer.android

import android.content.Context
import org.json.JSONObject

object LegalLibrary {
    @Volatile
    private var cached: LegalCatalog? = null

    @Volatile
    private var skillMap: Map<String, LegalSkill> = emptyMap()

    @Volatile
    private var expertMap: Map<String, LegalExpert> = emptyMap()

    fun init(context: Context) {
        if (cached != null) return
        synchronized(this) {
            if (cached != null) return
            val raw = context.assets.open("legal-skills-catalog.json").bufferedReader().use { it.readText() }
            val catalog = parseLegalCatalog(JSONObject(raw))
            cached = catalog
            skillMap = catalog.skills.associateBy { it.id }
            expertMap = catalog.experts.associateBy { it.id }
        }
    }

    val catalog: LegalCatalog get() = cached ?: LegalCatalog(
        1,
        LegalSkillSource(
            "Decikingship/legal-agent-skills",
            "https://github.com/Decikingship/legal-agent-skills",
            "", "", "MIT", "Copyright (c) 2026 John He (Decikingship)"
        ),
        emptyList(), emptyList()
    )

    val skills: List<LegalSkill> get() = catalog.skills
    val experts: List<LegalExpert> get() = catalog.experts
    val source: LegalSkillSource get() = catalog.source

    fun sourceFor(skill: LegalSkill): LegalSkillSource = skill.source ?: catalog.source
    fun sourceFor(expert: LegalExpert): LegalSkillSource = catalog.source

    fun skill(id: String): LegalSkill? = skillMap[id]
    fun expert(id: String): LegalExpert? = expertMap[id]

    fun skills(category: String?): List<LegalSkill> =
        if (category.isNullOrEmpty()) skills else skills.filter { it.category == category }

    fun experts(category: String?): List<LegalExpert> =
        if (category.isNullOrEmpty()) experts else experts.filter { it.category == category }

    private fun searchTokens(query: String): List<String> =
        query.lowercase().split(Regex("[\\s，,、]+")).filter { it.isNotEmpty() }

    fun searchSkills(query: String, category: String? = null): List<LegalSkill> {
        val pool = skills(category)
        val tokens = searchTokens(query)
        if (tokens.isEmpty()) return pool
        return pool.filter { s -> tokens.all { s.searchText.contains(it) } }
    }

    fun searchExperts(query: String, category: String? = null): List<LegalExpert> {
        val pool = experts(category)
        val tokens = searchTokens(query)
        if (tokens.isEmpty()) return pool
        return pool.filter { e -> tokens.all { e.searchText.contains(it) } }
    }

    fun linkedSkills(expert: LegalExpert): List<LegalSkill> = expert.skillIds.mapNotNull { skill(it) }

    fun promptContext(kind: String, id: String): String? {
        val guardrail = "如果规范要求调用外部法律检索接口、数据库或本地脚本，而当前环境无法实际执行，不得虚构执行结果、法条或案例；改为明确列出待核验、待调取的内容与需律师确认的事实。"
        if (kind == "skill") {
            val skill = skill(id) ?: return null
            return "当前启用法律工作技能「${skill.name}」（${skill.id}）。请严格按下面的技能规范执行。\n$guardrail\n\n--- 技能规范开始 ---\n${skill.body}\n--- 技能规范结束 ---"
        }
        if (kind == "expert") {
            val expert = expert(id) ?: return null
            val linked = linkedSkills(expert)
            val lines = linked.joinToString("\n") { "- ${it.name}（${it.id}）：${it.summary}" }
            return "当前启用专家工作流「${expert.name}」（${expert.id}）。请按下面的专家规范组织工作步骤、交付物与质量门禁。\n$guardrail\n\n--- 专家规范开始 ---\n${expert.body}\n--- 专家规范结束 ---\n\n专家引用的技能（如需展开某项技能的具体规则，可向律师说明）：\n${lines.ifEmpty { "（无）" }}"
        }
        return null
    }
}
