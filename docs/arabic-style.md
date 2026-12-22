# Wateen Arabic style guide (Saudi)

Wateen's Arabic is natural, modern Saudi Arabic: a neutral Saudi base with a
light Najdi/Riyadh feel. It should read like a knowledgeable Saudi friend who
knows health, not like an English app translated into فصحى.

## Voice
Natural, warm, clear, confident, respectful. Short sentences. No classical
phrasing, no literal translation, no heavy slang, no forced jokes, nothing too
local to be understood across Saudi Arabia.

| Instead of (formal) | Write (Wateen) |
|---|---|
| مستوى تعافيك جيد اليوم | تعافيك اليوم ممتاز |
| تحتاج إلى المزيد من النوم | جسمك يحتاج نوم أكثر |
| معدل ضربات قلبك مرتفع | نبضك أعلى من المعتاد |
| كيف تشعر اليوم؟ | كيف حاس اليوم؟ |
| يُنصح بشرب المزيد من الماء | لا تنسى تشرب موية |
| قم بتسجيل وجبتك | وش أكلت اليوم؟ |
| لم يتم العثور على | ما لقينا |
| جارٍ البحث… | ندوّر… |
| يمكنك فعل ذلك لاحقًا | تقدر تسويها بعدين |

## Everyday words
الحين (now), للحين (yet), وش (what), زين (good), شوي (a bit), موية (water),
البارحة (last night), بكرة (tomorrow), عشان (so that), لين (until), بعدين
(later), حقك (your, for things like "your AI"), مو (not), ما فيه (there's no).

## By area
- **Greetings and Today**: warm. صباح الخير، هذا وضع جسمك اليوم.
- **Health insights**: clear and specific. تقلّب نبضك أعلى من معدلك.
- **Coach**: conversational and personal, same personality as English.
- **Nutrition**: Saudi food words: كبسة، مندي، جريش، سليق، مطازيز، لبن، فنجال قهوة، صحن، نص صحن.
- **Notifications**: short and direct. تعافيك جاهز.
- **Sleep**: friendly and supportive. حاول تكون في السرير قبل 11.
- **Ramadan**: respectful: السحور، الإفطار، الصيام، وقت الأكل.
- **Medical and safety**: no casual tone. Precise and serious; say to see a doctor (or call 997 in an emergency).
- **Errors**: say what happened and what to do: ما قدرنا نوصل للسوار. قرّبه وجرّب مرة ثانية.

## Terms
- Recovery = التعافي, Strain = الإجهاد, Sleep need = احتياجك من النوم, Sleep debt = نقص النوم.
- HRV = تقلّب النبض (keep "HRV" in charts and where space is tight), Resting HR = نبض الراحة.
- REM = نوم الأحلام (never «أحلام» alone), Deep = عميق, Light = خفيف, Awake = صاحي.
- Band = السوار, Sensor = الحساس, Strap = السير, Pair = اقرن, Sync = زامن.
- Claim tags: Measured = مقاس, Estimate = تقدير, Pattern = نمط; "Likely related, not proven" = غالباً له علاقة، بس مو مثبت.
- Brand and product names stay as they are, in Latin script: Whoop, Apple Health (never «تطبيق الصحة»), Siri. iPhone in prose = الآيفون.
- Short UI labels and statuses use standard forms, not dialect: متصل / غير متصل / غير متاح / غير مقترن / تشغيل / إيقاف (not مربوط / مو مربوط / مو متاح / مطفي / شغّال). Dialect belongs in conversational text: greetings, Coach, tips, explanations.
- The person is addressed in the masculine by default; cycle-tracking text addresses women (سجّلي، تلبسين).

## Numbers, dates and units
Western digits (0-9) by default, in both languages. In Arabic the user can
pick Arabic-Indic digits (٠-٩) in setup and Settings (`AppDigits`, key
`app.digits`); English always uses Western digits. Text is built with Western
digits and converted at the end by `String.displayDigits` (tr() and Fmt do
this), so show numbers only through those. Times are 12-hour with ص/م (7:13 ص). Durations: «7 س 13 د», «45 د»,
«8 س» (a zero part is dropped). Units: ملغ، مل، لتر، غ، سعرة، نبضة/د، ملي ثانية،
دقيقة. Gregorian calendar for dates; the Hijri date (Umm al-Qura) is shown beside
it. Every number goes through `Fmt` (Wateen/Services/Fmt.swift); never call
`.formatted()` or `String(format:)` with the Arabic locale directly.

## How it's built
- All UI text lives in `Wateen/Resources/Localizable.xcstrings` (English keys, Saudi Arabic values). Text built in code goes through `tr("English format %@", …)`.
- The language is chosen in setup (first screen) and in Settings, independent of the iPhone language, and saved. Switching is live for the UI; Siri and notification texts follow on the next launch.
- Arabic turns on right-to-left layout. The hypnogram and night bars run right to left (bedtime on the right). Value scales (dot strips) stay left to right.
- Time-of-day pickers use `TimeField`/`TimeWheelPicker` (the system wheel shows Arabic-Indic digits).
- The widget reads the language and digits from the App Group (`widget.arabic`, `widget.arabicDigits`) and has its own small string table.
- `WateenUITests/ArabicAuditTests` renders every screen in Arabic and fails on Latin words outside the brand/unit allowlist or on digits in the wrong form. CI publishes the report and screenshots to the `ui-audit` branch. The `audit_variants` input adds `arabic-arabic` (checks for leftover Western digits, branch `ui-audit-arabic-arabic`) and `english-western` (screenshots only).
- Coach and the meal estimator are told to reply in Saudi dialect when the app is in Arabic (`CoachContext.languageRules`).
