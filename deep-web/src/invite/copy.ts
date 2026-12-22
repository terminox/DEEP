import type { Platform } from '../platform.ts'
import type { InviteKind } from './invite.ts'

export type InviteCopy = {
  lang: 'en' | 'th'
  /** A newline in a line or note is a chosen break: browsers split Thai mid-phrase. */
  pages: Record<InviteKind, { headline: string; line: string }>
  get: string
  note: Record<Platform, string>
  codeLabel: string
}

const en: InviteCopy = {
  lang: 'en',
  pages: {
    session: {
      headline: 'Breathe with me',
      line: 'A friend saved you a quiet moment in DEEP. Come as you are.',
    },
    garden: {
      headline: 'Come grow with me',
      line: 'A friend is growing a small garden in DEEP. There is a seedling waiting for you too.',
    },
    home: {
      headline: 'Come rest with me',
      line: 'A friend found a soft place to pause, and thought of you. Stay as long as you like.',
    },
  },
  get: 'Get DEEP',
  note: {
    ios: 'When you tap Get DEEP, your invite is copied so DEEP can recognise it.',
    android: 'Your invite goes with you to Google\u00a0Play, so DEEP can recognise it.',
    other: 'Open this link on your phone, and your invite comes with you.',
  },
  codeLabel: 'You can also enter this code in DEEP.',
}

const th: InviteCopy = {
  lang: 'th',
  pages: {
    session: {
      headline: 'มาหายใจไปด้วยกันนะ',
      line: 'เพื่อนเก็บช่วงเวลาเงียบ\u00a0ๆ ใน DEEP ไว้ให้คุณ\nมาแบบที่คุณเป็นได้เลย',
    },
    garden: {
      headline: 'มาเติบโตไปด้วยกันนะ',
      line: 'เพื่อนกำลังปลูกสวนเล็ก\u00a0ๆ ใน DEEP\nและมีต้นกล้าอีกต้นรอคุณอยู่',
    },
    home: {
      headline: 'มาพักใจด้วยกันนะ',
      line: 'เพื่อนเจอที่พักใจอันอ่อนโยน แล้วก็นึกถึงคุณ\nอยู่นานเท่าที่ใจอยากอยู่ได้เลย',
    },
  },
  get: 'ดาวน์โหลด DEEP',
  note: {
    ios: 'เมื่อแตะดาวน์โหลด เราจะคัดลอกคำเชิญไว้ให้\nเพื่อให้ DEEP จำคำเชิญของคุณได้',
    android: 'คำเชิญจะตามคุณไปที่ Google Play\nเพื่อให้ DEEP จำคำเชิญของคุณได้',
    other: 'เปิดลิงก์นี้บนโทรศัพท์ แล้วคำเชิญจะตามคุณไปด้วย',
  },
  codeLabel: 'หรือจะใส่รหัสนี้ใน DEEP ก็ได้',
}

export const inviteCopy = (language: string): InviteCopy =>
  language.toLowerCase().startsWith('th') ? th : en
