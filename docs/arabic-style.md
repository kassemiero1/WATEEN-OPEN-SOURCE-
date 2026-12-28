# Wateen Arabic style guide (simple modern فصحى)

Wateen's Arabic is **simple, modern Standard Arabic**. It replaced the earlier Saudi dialect text. Any Arab reader should
understand it at once. It should read like a clear, friendly health app, not like a news
bulletin or a textbook.

## Voice
Warm, clear, confident, respectful. Everyday words, short sentences, correct grammar.
Prefer the plain verb to «تم» + noun or «قم بـ». No classical phrasing, no dialect, no slang.

| Instead of | Write (Wateen) |
|---|---|
| قم بتسجيل وجبتك | سجّل وجبتك |
| لم يتم العثور على نتائج | لا توجد نتائج |
| لا يمكن الاتصال (alone) | تعذّر الاتصال بالسوار. قرّبه وحاول مرة أخرى. |
| وش أكلت اليوم؟ | ماذا أكلت اليوم؟ |
| تقدر تسويها بعدين | يمكنك فعل ذلك لاحقًا |
| ندوّر… | جارٍ البحث… |

## Dialect words that must not come back
| Dialect | Use |
|---|---|
| الحين، للحين | الآن، حتى الآن / بعد |
| وش، ليش، وين، كم (how) | ما / ماذا، لماذا، أين، ما مدى |
| عشان، لين، بعدين | لـ / لأن، حتى، ثم / لاحقًا |
| مو، ما فيه، ما قدرنا | ليس / غير، لا يوجد، تعذّر |
| تقدر، لازم، تبي | يمكنك، يجب، تريد |
| زين، شوي، موية | جيد، قليلًا، ماء |
| اللي، هال…، هذي | الذي / التي / ما، هذا / هذه |
| حقك | drop it, or «الخاص بك»؛ "your AI" = الذكاء الاصطناعي الذي تستخدمه |
| البس، دوّر، سوّ، خلّ | ارتدِ، ابحث، أنشئ، أبقِ / اجعل |
| الصحيان، صاحي، بدري، بكرة | الاستيقاظ، مستيقظ، مبكرًا، غدًا |

## By area
- **Greetings and Today**: warm. صباح الخير، هذه حالة جسمك اليوم.
- **Health insights**: clear and specific. تقلّب نبضك أعلى من معدلك.
- **Coach**: replies in simple فصحى with the same personality as English, and still understands Saudi and Gulf dialect.
- **Nutrition**: dishes keep the names people know: كبسة، مندي، جريش، سليق، مطازيز، لبن. Portions: طبق، نصف طبق، كوب، فنجان، قطعة / حبة.
- **Notifications**: short and direct. تعافيك جاهز.
- **Sleep**: supportive. حاول أن تكون في السرير قبل 11.
- **Ramadan**: respectful: السحور، الإفطار، الصيام، وقت الأكل.
- **Medical and safety**: precise and serious; say to see a doctor (or call 997 in an emergency).
- **Errors**: say what happened and what to do: تعذّر الوصول إلى السوار. قرّبه وحاول مرة أخرى.
- **Journal questions** start with هل: هل شربت ما يكفي من الماء؟

## Terms
- Recovery = التعافي, Strain = الإجهاد, Sleep need = احتياجك من النوم, Sleep debt = نقص النوم.
- HRV = تقلّب النبض (keep "HRV" in charts and where space is tight), Resting HR = نبض الراحة.
- REM = نوم الأحلام (never «أحلام» alone), Deep = عميق, Light = خفيف, Awake = مستيقظ.
- Band = السوار, Sensor = الحساس, Strap = السير, Pair = اقرن, Sync = زامن.
- Claim tags: Measured = مقاس, Estimate = تقدير, Pattern = نمط; "Likely related, not proven" = مرتبط غالبًا، لكنه غير مثبت.
- Brand and product names stay as they are, in Latin script: Whoop, Apple Health (never «تطبيق الصحة»), Siri. iPhone in prose = الآيفون.
- Statuses: متصل / غير متصل / غير متاح / غير مقترن / تشغيل / إيقاف. Work in progress: «جارٍ …». Buttons that act on an item use the noun form: حذف، إضافة، حفظ، عرض.
- Heart rate zones = نطاقات النبض. Pace of Aging = سرعة التقدّم في العمر.
- Tanween goes on the letter before the alif: يومًا، جدًا، مثلًا.
- The person is addressed in the masculine by default; cycle-tracking text addresses women (سجّلي، ترتدين).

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

Counted nouns follow the number: يوم، يومان / يومين، 3 أيام، 11 يومًا، 100 يوم. `ArabicCount`
(iPhone) and `Words.count` (Android) do this for يوم، ليلة، ساعة، دقيقة، أسبوع، شهر، تمرين، مرة;
a fixed number inside a text must be written correctly by hand.

## How it's built
- All UI text lives in `Wateen/Resources/Localizable.xcstrings` (English keys, Arabic values; Android reads the same files). Text built in code goes through `tr("English format %@", …)`.
- The language is chosen in setup (first screen) and in Settings, independent of the iPhone language, and saved. Switching is live for the UI; Siri and notification texts follow on the next launch.
- Arabic turns on right-to-left layout. The hypnogram and night bars run right to left (bedtime on the right). Value scales (dot strips) stay left to right.
- Time-of-day pickers use `TimeField`/`TimeWheelPicker` (the system wheel shows Arabic-Indic digits).
- The widget reads the language and digits from the App Group (`widget.arabic`, `widget.arabicDigits`) and has its own small string table.
- `WateenUITests/ArabicAuditTests` renders every screen in Arabic and fails on Latin words outside the brand/unit allowlist or on digits in the wrong form. CI publishes the report and screenshots to the `ui-audit` branch. The `audit_variants` input adds `arabic-arabic` (checks for leftover Western digits, branch `ui-audit-arabic-arabic`) and `english-western` (screenshots only). `audit_shards` splits a run over up to 5 Macs (all screens: about 90 minutes on one).
- Coach and the meal estimator are told to reply in simple Modern Standard Arabic when the app is in Arabic (`CoachContext.languageRules`).
