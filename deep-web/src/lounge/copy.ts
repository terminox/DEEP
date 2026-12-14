export type LoungeCopy = { lang: 'en' | 'th'; headline: string; line: string; posterAlt: string }

const en: LoungeCopy = {
  lang: 'en',
  headline: "Come pause with me in DJ Fuku's Lounge",
  line: 'Live music, and the whole world taking a breath together. Get DEEP to join.',
  posterAlt: 'DJ Fuku',
}

const th: LoungeCopy = {
  lang: 'th',
  headline: 'มาหยุดพักไปด้วยกันที่เลานจ์ของ DJ Fuku',
  line: 'ฟังดนตรีสดและหยุดพักไปพร้อมกับโลกใบนี้ ดาวน์โหลด DEEP เพื่อเข้าร่วม',
  posterAlt: 'DJ Fuku',
}

export const loungeCopy = (language: string): LoungeCopy =>
  language.toLowerCase().startsWith('th') ? th : en
