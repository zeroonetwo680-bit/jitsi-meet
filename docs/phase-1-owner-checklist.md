# المرحلة 1: المطلوب من المالك (Coolify + Cloudflare + الفايروول)

التغييرات في الكود جاهزة على `master` ولم يُنشر شيء. نفّذ الخطوات بالترتيب، ثم اعمل **Redeploy** للـ stack مرة واحدة في وقت مفيش فيه محاضرات.

الملخص: تثبيت كل صور Jitsi على إصدار واحد `stable-11509-2` (من `ghcr.io/jitsi`)، سيرفر TURN جديد (خدمة `turn`)،
و`channelLastN = 4`. التفاصيل: [jitsi-versions.md](jitsi-versions.md)، [jitsi-turn.md](jitsi-turn.md)، [jitsi-load-test.md](jitsi-load-test.md).

> تنبيه مهم: صور Docker Hub `jitsi/*:stable` اللي كان السيرفر بيسحبها **متوقفة من يونيو 2026** (إصدار 11031)، والإصدار الجديد
> 11509 فيه تغييرات كبيرة (الحاويات بتشتغل من غير root، الـ web على بورت 8000، Jibri من غير snd-aloop). الكود متعدّل لكل ده،
> بس **لم يُجرَّب على السيرفر**، فاعمل النشر في وقت هادي واتبع فحوصات البند 5.
>
> **اتجرّب محليًا (2026-12-07):** الـ stack كله اشتغل على Docker: دخول المدرب والطالب بالتوكن، الصوت/الصورة عن طريق الـ JVB،
> TURN بيوصل للمتصفح، التسجيل بيبدأ لوحده ويتنقل لمكتبة التسجيلات. الاختبار ده كشف عيبين **غالبًا موجودين على السيرفر الحي دلوقتي**
> واتصلّحوا في الكود:
> 1. **كل طالب بيدخل مشرف (moderator):** jicofo كان بيدي صلاحية المشرف لأي حد معاه توكن. اتقفل (`JICOFO_ENABLE_AUTH=0`)،
>    والمشرف بقى من التوكن بس.
> 2. **التسجيل ماكانش هيشتغل أبدًا:** حساب الـ recorder بتاع Jibri كان على دومين prosody مش بيخدمه (`recorder.meet.jitsi`).
>    اتصلّح (`XMPP_HIDDEN_DOMAIN`).

## 1. Cloudflare

1. **DNS** > Add record:

   | Type | Name | IPv4 | Proxy |
   |---|---|---|---|
   | A | `turn` | نفس IP السيرفر (قيمة `JVB_ADVERTISE_IPS`) | **DNS only (السحابة رمادي)** |

   لازم يكون رمادي: Cloudflare ما بيمرّرش TURN.
2. **API Token** (My Profile > API Tokens > Create Token > Custom):
   * Permissions: `Zone` / `DNS` / `Edit` و`Zone` / `Zone` / `Read`
   * Zone Resources: `Include` / `Specific zone` / `geniusesksa.com`
   * احفظ التوكن، هيتحط في Coolify في الخطوة الجاية. (ده لشهادة Let's Encrypt بتاعة `turn.geniusesksa.com` بس.)

## 2. Coolify: Environment Variables للـ Jitsi stack

| المتغير | القيمة | ملاحظة |
|---|---|---|
| `JITSI_TAG` | `stable-11509-2` | **لو موجود بقيمة `stable` لازم يتغيّر أو يتمسح**، وإلا هيكسر التثبيت |
| `TURN_HOST` | `turn.geniusesksa.com` | جديد |
| `TURN_CF_API_TOKEN` | توكن Cloudflare من الخطوة 1 | جديد، سرّي |
| `SERVICE_PASSWORD_TURN` | (Coolify بيولّده لوحده) | اتأكد إنه ظهر بعد ما Coolify يقرأ الـ compose الجديد |

اختياري (القيم الافتراضية مناسبة): `TURN_PORT=3478`، `TURNS_PORT=5349`، `TURN_TRANSPORT=udp,tcp`، `TURN_MIN_PORT=49160`، `TURN_MAX_PORT=49359`.
باقي المتغيرات (`PUBLIC_URL`، `JVB_ADVERTISE_IPS`، `JWT_APP_SECRET`، `RECORDER_*`، `TOKEN_AUTH_URL`) زي ما هي.

## 3. Coolify: الدومين والخدمات

* **خدمة `web`:** الواجهة بقت على بورت **8000** بدل 80. في إعدادات دومين خدمة `web` خليه:
  `https://meet.geniusesksa.com:8000` (الـ `:8000` هنا معناه بورت الحاوية، الزوار هيفضلوا يفتحوا الرابط من غير بورت).
  لو Coolify أخد البورت تلقائيًا من `SERVICE_FQDN_WEB_8000` يبقى تمام. علامة المشكلة: `Bad Gateway` بعد النشر.
* **خدمة `turn` جديدة:** من غير دومين. بتشتغل بـ `network_mode: host`؛ لو Coolify رفض ده بلّغنا.
* الـ volumes الجديدة (`prosody-cfg`، `prosody-data`، `jibri-storage`، `turn-data`) بتتعمل لوحدها.

## 4. الفايروول على السيرفر (وفي لوحة مقدّم الخدمة لو فيها فايروول)

```bash
sudo ufw allow 10000/udp         # موجود قبل كده (ميديا الـ JVB)
sudo ufw allow 3478/udp
sudo ufw allow 3478/tcp
sudo ufw allow 5349/tcp
sudo ufw allow 49160:49359/udp
sudo ufw status
```

موديول `snd-aloop` مبقاش مطلوب لـ Jibri (وجوده ما يضرّش).

## 5. بعد النشر (Redeploy) افحص

1. `https://meet.geniusesksa.com` بيفتح، وتسجيل الدخول من الأكاديمية بيدخّلك المحاضرة.
2. محاضرة تجريبية فيها اتنين، وبعدين تلاتة (عشان الـ JVB يشتغل): صوت وصورة ومشاركة شاشة شغّالين.
   **الطالب لازم ما يشوفش** أزرار المشرف (كتم الكل، طرد، إنهاء المحاضرة للجميع)؛ المدرب بس اللي يشوفها.
   لو `JICOFO_ENABLE_AUTH` متسجّل في Coolify بقيمة 1، امسحه.
3. Log خدمة `turn` فيه: `TURN on 3478 (udp+tcp) and TURN over TLS on 5349 for turn.geniusesksa.com`.
4. Log خدمة `jibri` فيه سطور `ABAQERA-CHECK OK` ومفيش `FAIL`؛ وجرّب تسجيل محاضرة قصيرة وتأكد إنها ظهرت في «التسجيلات».
5. اختبار TURN: من جهاز على شبكة بتقفل UDP (أو بعد قفل UDP على اللابتوب) ادخل محاضرة واتأكد إن الصوت والصورة شغّالين
   (`chrome://webrtc-internals` بيبيّن `relay`).
6. لو كله تمام، امسح الـ volumes القديمة على السيرفر: `prosody-config` و`jibri-recordings` (`docker volume ls`).

لو حاجة باظت: ارجع للـ commit اللي قبل التغييرات في Coolify (Deploy على commit `625a12ce8`) ورجّع دومين `web` لبورت 80.

## 6. بعد كده

اختبار الحمل 25 ← 50 ← 100 حسب [jitsi-load-test.md](jitsi-load-test.md): محتاج توكن اختبار من الـ API وجهاز أو اتنين مؤجّرين
لتشغيل المتصفحات الوهمية (مش على سيرفر المحاضرات).
