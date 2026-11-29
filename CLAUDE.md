# تطبيق الثقافة المالية للأطفال (العراق)

تطبيق تعليمي للأطفال من 6 إلى 12 سنة. **لا توجد أموال حقيقية**: كل رصيد داخل التطبيق هو **رصيد محاكاة** تعليمي.

## الفريق (`.claude/agents/`)
| القسم | الوكلاء |
|---|---|
| المنتج | product-manager |
| التقنية | tech-lead, backend-dev, frontend-dev, parent-dashboard-dev |
| الجودة | code-reviewer, qa-tester |
| المحتوى | kids-content-manager, story-writer |
| التصميم | ux-designer |
| الامتثال | privacy-officer |
| التسويق | marketing-manager, social-media-specialist |

## مسارات العمل الإلزامية
1. **ميزة جديدة:** product-manager ← privacy-officer (إن مسّت البيانات) ← ux-designer ← tech-lead (اعتماد) ← المطوّر ← code-reviewer ← qa-tester ← دمج.
2. **قصة:** story-writer يكتب في `content/stories/draft/` ← kids-content-manager يعتمد وينقل إلى `content/stories/approved/`. لا يُستخدم في التطبيق إلا `approved/`.
3. **منشور:** social-media-specialist يكتب في `docs/marketing/posts/` ← marketing-manager + kids-content-manager + privacy-officer (عند ذكر البيانات) ← نشر.

## أين تُحفظ المخرجات
| المجلد | المالك |
|---|---|
| `docs/product/` | product-manager |
| `docs/architecture/` و`approvals/` | tech-lead |
| `docs/security/` | tech-lead + privacy-officer |
| `docs/design/` | ux-designer |
| `docs/privacy/` و`reviews/` | privacy-officer |
| `docs/reviews/` | code-reviewer |
| `docs/qa/` | qa-tester |
| `docs/marketing/` و`posts/` | marketing-manager, social-media-specialist |
| `content/curriculum/` | kids-content-manager |
| `content/stories/draft/` | story-writer |
| `content/stories/approved/` | kids-content-manager |
| `app/` | frontend-dev |
| `backend/` | backend-dev |
| `parent-dashboard/` | parent-dashboard-dev |
| `tests/` | qa-tester |

## قواعد لا استثناء فيها
- لا أموال حقيقية، ولا إعلانات، ولا مشتريات يصل إليها الطفل، ولا دردشة بين الأطفال.
- لا تُعالج بيانات طفل دون موافقة ولي أمر مسجّلة.
- لا أسرار (مفاتيح، كلمات مرور) داخل المستودع.
- الفئتان العمريتان 6-8 و9-12 تُراعيان في كل محتوى وشاشة.
