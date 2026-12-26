package export

import "github.com/frankji-groundcontrol/insideout/server/internal/audienceview"

// Renderer holds only the labels supplied by the app. A PRD's own title and
// text remain in the language its authors used.
type Renderer struct {
	lang, empty, projected, why, carried string
	labels                               map[string]string
}

func ForLocale(locale string) Renderer {
	if audienceview.Locale(locale) == "zh-CN" {
		return chinese
	}
	return english
}

var english = Renderer{
	lang:      "en",
	empty:     "(not yet written)",
	projected: "Projected from the working version; the PRD core stays the single source.",
	why:       "Why you read this: ",
	carried:   "(not yet written — carried as an open question)",
	labels: map[string]string{
		"background":   "Background & Problem Statement",
		"users":        "Target Users & Personas",
		"goals":        "Goals & Success Metrics",
		"nonGoals":     "Non-Goals",
		"stories":      "User Stories & Scenarios",
		"requirements": "Functional Requirements",
		"constraints":  "Constraints & Dependencies",
		"risks":        "Risks & Open Questions",
	},
}

var chinese = Renderer{
	lang:      "zh-CN",
	empty:     "（尚未撰写）",
	projected: "本视图来自工作版本，内容随 PRD 原文更新。",
	why:       "为什么读这一节：",
	carried:   "（尚未撰写，列为待决问题）",
	labels: map[string]string{
		"background":   "背景与问题陈述",
		"users":        "目标用户与画像",
		"goals":        "目标与成功指标",
		"nonGoals":     "非目标",
		"stories":      "用户故事与场景",
		"requirements": "功能需求",
		"constraints":  "约束与依赖",
		"risks":        "风险与待决问题",
	},
}
