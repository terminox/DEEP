import { env } from "../env.js";

export interface Email {
  to: string;
  subject: string;
  text: string;
  html: string;
}

/** Something that can deliver an email. Throws when delivery fails. */
export interface MailSending {
  send(email: Email): Promise<void>;
}

/** Delivers through Resend's HTTP API. */
export class ResendMailer implements MailSending {
  constructor(
    private readonly apiKey: string,
    private readonly from: string,
  ) {}

  async send(email: Email): Promise<void> {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        authorization: `Bearer ${this.apiKey}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({ from: this.from, ...email }),
      signal: AbortSignal.timeout(10_000),
    });
    if (!res.ok) {
      throw new Error(`Resend answered ${res.status}: ${await res.text()}`);
    }
  }
}

/**
 * Local development: prints the email instead of sending it, and keeps it in
 * `outbox` so the verify scripts can read the code back.
 */
export class LogMailer implements MailSending {
  readonly outbox: Email[] = [];

  async send(email: Email): Promise<void> {
    this.outbox.push(email);
    console.log(`[mail] to=${email.to} subject=${JSON.stringify(email.subject)}\n${email.text}`);
  }
}

function configuredMailer(): MailSending | null {
  if (env.RESEND_API_KEY) return new ResendMailer(env.RESEND_API_KEY, env.MAIL_FROM);
  if (env.MAIL_LOG_ONLY) return new LogMailer();
  return null;
}

/** The process's mailer, or null when email is not configured. */
export const mailer: MailSending | null = configuredMailer();
