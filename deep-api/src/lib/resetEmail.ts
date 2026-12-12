import type { Email } from "./mailer.js";
import type { SupportedLanguage } from "./requestLanguage.js";

interface Copy {
  subject: string;
  greeting: (name: string) => string;
  intro: string;
  expiry: string;
  ignore: string;
  signoff: string;
}

const COPY: Record<"en" | SupportedLanguage, Copy> = {
  en: {
    subject: "Your DEEP password reset code",
    greeting: (name) => `Hi ${name},`,
    intro: "Enter this code in DEEP to choose a new password:",
    expiry: "The code works for 15 minutes.",
    ignore: "If you didn't ask to reset your password, you can ignore this email. Your password stays the same.",
    signoff: "Breathe easy,\nDEEP",
  },
  th: {
    subject: "รหัสสำหรับตั้งรหัสผ่าน DEEP ใหม่",
    greeting: (name) => `สวัสดี ${name}`,
    intro: "ใส่รหัสนี้ในแอป DEEP เพื่อตั้งรหัสผ่านใหม่",
    expiry: "รหัสนี้ใช้ได้ภายใน 15 นาที",
    ignore: "หากคุณไม่ได้ขอตั้งรหัสผ่านใหม่ ไม่ต้องทำอะไร รหัสผ่านของคุณยังเหมือนเดิม",
    signoff: "หายใจสบาย ๆ\nDEEP",
  },
};

function escapeHtml(s: string): string {
  return s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

/** The forgot-password email, in the language the request asked for. */
export function passwordResetEmail(
  to: string,
  displayName: string,
  code: string,
  language: SupportedLanguage | null,
): Email {
  const copy = COPY[language ?? "en"];
  const text = [
    copy.greeting(displayName),
    "",
    copy.intro,
    "",
    code,
    "",
    copy.expiry,
    copy.ignore,
    "",
    copy.signoff,
  ].join("\n");

  const p = (s: string) =>
    `<p style="margin:0 0 16px;font-size:16px;line-height:1.5;color:#3d2a4d">${escapeHtml(s).replace(/\n/g, "<br>")}</p>`;
  const html = `<!DOCTYPE html>
<html><body style="margin:0;padding:32px 24px;background:#f7f2ee;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif">
<div style="max-width:480px;margin:0 auto">
${p(copy.greeting(displayName))}
${p(copy.intro)}
<p style="margin:8px 0 24px;font-size:36px;letter-spacing:8px;font-weight:600;color:#3d2a4d">${code}</p>
${p(copy.expiry)}
${p(copy.ignore)}
${p(copy.signoff)}
</div>
</body></html>`;

  return { to, subject: copy.subject, text, html };
}
