// Invented people with a product idea. `opening` is all the coach gets for free;
// `facts` are what the person knows and says only when asked. Nothing here is real.
// `special` is what people of that industry must settle and others need not.
const f = (who, problem, today, whyNow, goal, notNow, risk, limit, special) => ({ who, problem, today, whyNow, goal, notNow, risk, limit, ...(special && { special }) });

export const SCENARIOS = [
  {
    id: "trip-photos", locale: "en-US", title: "Trip memories", opening: "An app where friends collect the photos of a trip together.",
    facts: f("Groups of four to eight friends who travel together once a year", "Everyone's photos stay on their own phone, and a third are never shared", "They drop some into a chat, where they are squeezed and lost", "Your own group goes to Portugal in June and wants to try it", "Eight of ten trips have photos from every traveller a week after coming home", "Printed photo books come later", "People open it once after the trip and never again", "It has to work with roaming switched off", "Someone in a photo can have it removed for everybody"),
  },
  {
    id: "agreeing", locale: "en-US", title: "Desk booking", opening: "We want people to book desks in our office.",
    style: "You are easy-going. When the coach suggests an answer that does not contradict what you know, answer with a short yes, such as 'Yes, exactly', and do not repeat its words. Where the coach leaves a choice to you that you know nothing about, say 'you decide'.",
    facts: f("Project staff who come in two or three days a week", "On Tuesdays people walk around for a desk and some go home again", "A paper list at the reception", "The company gives up one floor in April", "You have no number yet, but would agree to a sensible one the coach suggests", "Meeting rooms are not part of it", "People book and do not come", "It must use the company login"),
  },
  {
    id: "shift-swap", locale: "en-US", title: "Shift swaps", opening: "I want an app where staff can swap shifts.",
    facts: f("Nurses on hospital wards with rotating rosters, not all staff", "A nurse who falls ill at night finds no cover, so the ward runs one person short", "They post in a chat group and the head nurse retypes the roster into a spreadsheet", "The hospital group merges three rosters in March", "Uncovered shifts drop from 14 a month to under 5", "Payroll changes are out of scope", "Head nurses fear losing control over who works", "Every swap must respect the 11 hour rest rule"),
  },
  {
    id: "lesson-notes", locale: "en-US", title: "Offline notes", opening: "Teachers should be able to write lesson notes offline.",
    facts: f("Teachers in rural primary schools who share one laptop per class", "Notes typed during an outage are lost and get rewritten in the evening", "They write on paper and type it up at home", "The new inspection from September asks for daily notes", "Nine of ten lessons have a note on the same day", "No grading or parent messages", "Two teachers edit the same note and one version vanishes", "It must run on laptops that are eight years old"),
  },
  {
    id: "returns", locale: "en-US", title: "Easier returns", opening: "Our web shop needs a better returns flow. Customers hate the current one.",
    facts: f("People who bought shoes and guessed the size wrong", "They wait 12 days for a refund and write to support twice on average", "They print a form, and support enters it by hand", "The carrier ends its paper labels in June", "Refund within 4 days for most returns", "Exchanges for another product come later", "Serial returners may abuse instant refunds", "Refunds above 200 euros need a person to approve them", "Worn or damaged shoes come back too, and support decides on photos whether to refund"),
  },
  {
    id: "allergy", locale: "en-US", title: "Allergy menu", opening: "An app that tells guests what they can eat in a restaurant.",
    facts: f("Parents eating out with a child who has a nut allergy", "Waiters answer from memory, and one guest was taken to hospital last year", "Parents phone ahead or bring their own food", "A chain of 9 restaurants offered to pilot it in spring", "Staff answer an allergy question in under a minute", "Calorie counting is not planned", "A wrong answer can harm someone, so liability is unclear", "The kitchen has no computer, only a tablet at the till", "The app only repeats what the chef confirmed; it never gives its own judgement on safety"),
  },
  {
    id: "impatient", locale: "en-US", title: "Meeting summaries", opening: "AI meeting summaries for our team. Just write the PRD now, I have five minutes.",
    style: "You are in a hurry and say so, but you do answer a question when it is short and clearly useful.",
    facts: f("Account managers who have six client calls a day", "Promises made to clients are forgotten, and two contracts were lost over it", "They type notes during the call and miss half of it", "A big client demanded written follow-ups from January", "A follow-up mail leaves within one hour of the call", "Internal meetings are not covered", "Clients may refuse to be recorded", "Recordings may not leave the EU"),
  },
  {
    id: "everyone", locale: "en-US", title: "Habit tracker", opening: "A habit tracker for everyone. It should be fast and really easy to use.",
    style: "At first you insist it is for everyone. If the coach pushes for one group, you admit who you had in mind.",
    facts: f("People in the first three months after a heart attack", "They stop their exercises after about two weeks once rehab ends", "A paper diary from the clinic that nobody looks at", "The clinic loses its phone nurse in autumn", "You do not know a good target yet and say so", "No food logging", "A reminder could push someone to train while unwell", "The clinic must be able to see the log without a new login"),
  },
  {
    id: "unsure", locale: "en-US", title: "Tool library", opening: "I'd like neighbours to lend each other tools.",
    style: "You have talked to only three neighbours. When asked for evidence or numbers, say honestly that you have none.",
    facts: f("Flat owners in one housing block of 80 homes", "They buy a drill for a single hole and it lies around for years", "They ask in the lift or buy the cheapest one", "There is no special reason why now", "You have no number in mind for success", "No payments between neighbours", "Broken tools could cause fights, and you do not know who pays", "The house rules forbid storing tools in the hallway"),
  },
  {
    id: "field-reports", locale: "en-US", title: "Site reports", opening: "Construction site reports take forever, we need to digitise them.",
    facts: f("Foremen on road works with a crew of up to 12", "They spend 50 minutes each evening on the daily report", "A paper form, photographed and sent to the office", "Since this year the client pays only against complete daily reports", "The report takes under 10 minutes", "No time tracking for the crew", "Gloves and rain make a phone hard to use", "There is often no signal on site"),
  },
  {
    id: "pharmacy", locale: "zh-CN", title: "药品提醒", opening: "我想做一个提醒老人吃药的小程序。",
    facts: f("独居、每天要吃四种以上药的老人，付钱和设置的是他们的子女", "老人经常忘记是否已经吃过，有人重复吃了降压药", "用分格药盒，子女每晚打电话确认", "社区医院从四月起不再上门随访", "漏服次数从每周五次降到一次以内", "不做在线买药", "老人不愿意觉得自己被监视", "老人看不清小字，也不会打字", "小程序只提醒，不给用药建议；漏服后要不要补吃由医生决定"),
  },
  {
    id: "canteen", locale: "zh-CN", title: "食堂预订", opening: "公司食堂太挤了，想做个预订系统。",
    facts: f("在总部上班的约六百名员工，主要是午休只有四十五分钟的客服组", "客服组排队要二十五分钟，经常来不及吃完", "大家错峰全靠自觉，有人干脆点外卖", "下个月另一栋楼的食堂要装修关闭", "客服组排队时间降到八分钟以内", "暂时不做线上付款", "订了不来会浪费食物", "食堂师傅只能看打印出来的单子"),
  },
  {
    id: "tutoring", locale: "zh-CN", title: "错题本", opening: "给学生做一个错题本应用，拍照就能整理。",
    facts: f("初三学生，家里没有请家教的", "同样的错误在考试里反复出现，整理一次错题要一个多小时", "把卷子剪下来贴在本子上", "离中考只剩五个月", "整理一道题不超过一分钟", "不提供现成答案", "学生只拍照，从不复习", "学校不允许带手机进教室", "有些学生不满十四岁，需要家长同意才能收集他们的信息"),
  },
  {
    id: "vendor", locale: "zh-CN", title: "供应商对账", opening: "我们财务每个月和供应商对账很痛苦，想自动化。",
    facts: f("两名负责一百二十家供应商的应付会计", "每月对账花六个工作日，上个季度多付了三笔款", "供应商发来表格，会计逐行和系统核对", "其中一名会计六月休产假", "对账缩短到两个工作日", "不改付款审批流程", "供应商的表格格式各不相同", "财务系统只能导出，不能写入", "发现差异后必须由另一个人复核，不能同一个人既改又批"),
  },
  {
    id: "loan-check", locale: "en-US", title: "Loan pre-check", opening: "We want a tool that tells small businesses quickly whether they can get a loan from us.",
    facts: f("Owners of shops and restaurants with fewer than ten staff", "They wait 15 days for an answer and 40 percent give up on the way", "They bring paper statements to a branch, and an officer types them in", "A competitor began answering within one day this summer", "A first answer within one working day", "Loans above 50,000 euros stay with the officers", "People who are refused may feel treated unfairly", "It has to use the credit bureau the bank already has a contract with", "Every refusal needs a reason a person can check, and the owner can ask an officer to look again"),
  },
  {
    id: "lab-samples", locale: "en-US", title: "Sample tracking", opening: "Our biotech lab keeps losing track of samples. We need software for that.",
    facts: f("Eight technicians who prepare cell samples for the stability studies", "Last quarter 23 samples were thawed twice and had to be thrown away", "Handwritten labels and a shared spreadsheet", "An inspection by the regulator is announced for May", "No sample lost or thawed twice in a quarter", "Ordering of lab supplies is left out", "Technicians skip the scan when they are in a rush", "Labels must survive minus 80 degrees", "Every change to a record must show who made it, when and why, and the old value must stay"),
  },
  {
    id: "machine-stops", locale: "en-US", title: "Line stops", opening: "In our factory the lines stop too often and nobody knows why. We want an app for it.",
    facts: f("Shift leaders on three bottling lines", "Short stops add up to 70 minutes per shift and their causes are not written down", "A whiteboard that is wiped after every shift", "A fourth line starts in October with the same crew", "Nine of ten stops have a cause noted before the shift ends", "No planning of repairs", "Operators fear the numbers will be used against them", "Operators wear gloves and have ten seconds at most", "The app may only read from the machines, never control them, and has to go on working when the network is down"),
  },
  {
    id: "field-data", locale: "zh-CN", title: "野外数据", opening: "我们课题组想要一个记录野外观测数据的工具。",
    facts: f("在湿地做鸟类调查的研究生，一共六个人", "每次野外回来要花两天录入数据，去年有一批数据对不上", "先写在纸质表格上，再录入电子表格", "明年三月项目要做中期评审", "回来当天就能完成录入", "不做统计分析", "手机没电或者进水会丢数据", "野外没有信号", "论文发表时要公开原始数据，别人要能查到每条记录是谁、用什么方法测的"),
  },
];
