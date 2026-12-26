package audienceview

import (
	"slices"
	"strings"

	"github.com/frankji-groundcontrol/insideout/server/internal/readiness"
)

// Locale defaults to English for existing clients and unsupported languages.
func Locale(locale string) string {
	if strings.EqualFold(locale, "zh") || strings.EqualFold(locale, "zh-CN") {
		return "zh-CN"
	}
	return "en-US"
}

// Localized keeps the reading order and keys of the original projection.
// Copy the shared slice before changing its strings for this request.
func Localized(audience, locale string) (Projection, error) {
	p, err := Get(audience)
	if err != nil || Locale(locale) != "zh-CN" {
		return p, err
	}
	text := chineseViews[audience]
	p.Title, p.Purpose = text.title, text.purpose
	p.Sections = slices.Clone(p.Sections)
	for i, pick := range p.Sections {
		p.Sections[i].Why = text.why[pick.Key]
	}
	return p, nil
}

// Readiness translates only the live view. A saved commit keeps the text
// its author recorded and the readiness rules do not depend on language.
func Readiness(sections map[string]string, audience, locale string) readiness.AudienceReadiness {
	result := readiness.Assess(sections)[audience]
	if Locale(locale) != "zh-CN" {
		return result
	}
	result.CarryIntoCommit = result.CarryIntoCommit[:0]
	for i, gap := range result.Gaps {
		if gap.Priority == readiness.ValidateLate {
			result.Gaps[i].Reason = "迟早有用，对该读者并非必需"
			continue
		}
		reason := chineseViews[audience].gap[gap.Section]
		result.Gaps[i].Reason = reason
		result.CarryIntoCommit = append(result.CarryIntoCommit, gap.Section+": "+reason+"（待决问题）")
	}
	return result
}

var chineseViews = map[string]struct {
	title, purpose string
	why, gap       map[string]string
}{
	"decision": {
		title:   "决策视图",
		purpose: "给负责人或决策者：为什么做、为什么是现在、投入与回报、风险，以及需要拍板的决定。",
		why: map[string]string{
			"background": "说明为什么做这件事、为什么是现在",
			"goals":      "本次决策要衡量的投入与回报",
			"nonGoals":   "这次押注刻意不包含的范围",
			"risks":      "现在需要回应的关键决策与风险",
		},
		gap: map[string]string{
			"background": "决策者需要的“为什么是它、为什么是现在”的论证",
			"goals":      "待决策的投入与回报",
			"risks":      "这个答案现在就需要的决定",
		},
	},
	"management": {
		title:   "管理视图",
		purpose: "给产品经理和团队：用户画像、路径、优先级、范围、依赖、假设和排期顺序。",
		why: map[string]string{
			"users":        "具体的目标用户与使用路径",
			"goals":        "对齐目标后的优先级",
			"requirements": "范围与先后顺序",
			"nonGoals":     "明确的范围边界",
			"constraints":  "依赖关系与关键假设",
		},
		gap: map[string]string{
			"users":        "用户画像与路径决定优先级",
			"goals":        "优先级需要明确的目标",
			"requirements": "范围与顺序取决于需求",
			"nonGoals":     "有了非目标，范围才算真实",
		},
	},
	"delivery": {
		title:   "交付视图",
		purpose: "给工程与测试：行为、状态、规则、边界、验收条件、依赖和证据。",
		why: map[string]string{
			"requirements": "具体行为、规则与验收标准",
			"constraints":  "系统边界与外部依赖",
			"stories":      "用于开发与测试的场景",
		},
		gap: map[string]string{
			"requirements": "供工程与测试使用的行为、规则与验收标准",
			"constraints":  "边界与依赖决定工作的形状",
		},
	},
	"validation": {
		title:   "共创与验证视图",
		purpose: "给早期用户、朋友和顾问：核心判断、可试用内容、不确定的假设，以及希望获得的反馈。",
		why: map[string]string{
			"background": "供对方回应的核心判断与可用素材",
			"users":      "这件事面向谁",
			"stories":    "对方可以亲自试用的场景",
			"risks":      "不确定的假设与希望收集的反馈",
		},
		gap: map[string]string{
			"background": "早期读者据以反馈的论点与可用素材",
			"users":      "具体的人物让反馈有针对性，而不只是客套",
		},
	},
}
