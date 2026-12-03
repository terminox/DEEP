import type { Language } from '../legal/document.ts'

export type Copy = {
  title: string
  loading: string
  verified: string
  verifiedLead: string
  passportNumber: string
  issued: string
  holder: string
  givenByMember: string
  memberSince: string
  garden: string
  sunlight: string
  reachedOn: (date: string) => string
  reached: string
  stageAhead: string
  practice: string
  sessions: string
  minutes: string
  practiceDays: string
  firstSession: string
  pause: string
  nightsAttended: string
  firstAttended: string
  hearts: string
  heartsUnit: string
  firstGiven: (date: string) => string
  messages: string
  messagesShared: string
  firstShared: string
  provenance: string
  nothingRecorded: string
  notFoundTitle: string
  notFoundBody: string
  unreachableTitle: string
  unreachableBody: string
  retry: string
  noCodeTitle: string
  noCodeBody: string
}

export const copy: Record<Language, Copy> = {
  en: {
    title: 'Verify a Growth Passport',
    loading: 'Checking this passport',
    verified: 'Verified',
    verifiedLead: 'This is a genuine DEEP Growth Passport, issued by the DEEP app.',
    passportNumber: 'Passport number',
    issued: 'Issued',
    holder: 'Holder',
    givenByMember: 'This name was given by the member. DEEP has not checked it against an identity document.',
    memberSince: 'Member since',
    garden: 'Mind Garden',
    sunlight: 'Sunlight',
    reachedOn: (date) => `Reached ${date}`,
    reached: 'Reached',
    stageAhead: 'Still ahead',
    practice: 'Practice',
    sessions: 'Sessions',
    minutes: 'Minutes',
    practiceDays: 'Practice days',
    firstSession: 'First session',
    pause: 'Global Pause',
    nightsAttended: 'Nights attended',
    firstAttended: 'First attended',
    hearts: 'Hearts sent',
    heartsUnit: 'hearts',
    firstGiven: (date) => `First given ${date}`,
    messages: 'Peace messages',
    messagesShared: 'Messages shared',
    firstShared: 'First shared',
    provenance:
      'These figures are recorded by the DEEP app from the member’s own practice. Hearts are in-app tokens that the member directs to causes. They are not money. Compare these figures with the document you hold.',
    nothingRecorded: 'This passport records no activity yet.',
    notFoundTitle: 'No passport found',
    notFoundBody:
      'This code does not match any passport issued by DEEP. A mistyped code is the likeliest cause. Check it against the code printed on the document and try again.',
    unreachableTitle: 'Could not check this passport',
    unreachableBody:
      'DEEP could not be reached just now, so this passport is neither confirmed nor rejected. Check your connection and try again.',
    retry: 'Try again',
    noCodeTitle: 'Verify a DEEP Growth Passport',
    noCodeBody:
      'A DEEP Growth Passport is a record of a member’s practice, exported from the DEEP app as a PDF. Each one carries a QR code that opens this page with its own code. Scan the QR code on the document to see what DEEP recorded, then compare it with the print.',
  },
  th: {
    title: 'ตรวจสอบพาสปอร์ตการเติบโต',
    loading: 'กำลังตรวจสอบพาสปอร์ตนี้',
    verified: 'ยืนยันแล้ว',
    verifiedLead: 'นี่คือพาสปอร์ตการเติบโตของ DEEP ฉบับจริง ออกโดยแอป DEEP',
    passportNumber: 'หมายเลขพาสปอร์ต',
    issued: 'วันที่ออก',
    holder: 'ผู้ถือ',
    givenByMember: 'ชื่อนี้สมาชิกเป็นผู้ระบุเอง DEEP ไม่ได้ตรวจสอบกับเอกสารยืนยันตัวตน',
    memberSince: 'เป็นสมาชิกตั้งแต่',
    garden: 'สวนแห่งใจ',
    sunlight: 'แสงแดด',
    reachedOn: (date) => `ถึงเมื่อ ${date}`,
    reached: 'ถึงแล้ว',
    stageAhead: 'ยังอยู่ข้างหน้า',
    practice: 'การฝึกฝน',
    sessions: 'เซสชัน',
    minutes: 'นาที',
    practiceDays: 'วันที่ฝึก',
    firstSession: 'เซสชันแรก',
    pause: 'Global Pause',
    nightsAttended: 'คืนที่เข้าร่วม',
    firstAttended: 'เข้าร่วมครั้งแรก',
    hearts: 'หัวใจที่ส่ง',
    heartsUnit: 'หัวใจ',
    firstGiven: (date) => `มอบครั้งแรก ${date}`,
    messages: 'ข้อความแห่งสันติ',
    messagesShared: 'ข้อความที่แบ่งปัน',
    firstShared: 'แบ่งปันครั้งแรก',
    provenance:
      'ตัวเลขเหล่านี้บันทึกโดยแอป DEEP จากการฝึกฝนของสมาชิกเอง หัวใจคือโทเคนในแอปที่สมาชิกเลือกมอบให้ด้านต่าง ๆ ไม่ใช่เงิน โปรดเทียบตัวเลขเหล่านี้กับเอกสารที่คุณถืออยู่',
    nothingRecorded: 'พาสปอร์ตนี้ยังไม่มีกิจกรรมที่บันทึกไว้',
    notFoundTitle: 'ไม่พบพาสปอร์ต',
    notFoundBody:
      'รหัสนี้ไม่ตรงกับพาสปอร์ตใดที่ DEEP เคยออก สาเหตุที่เป็นไปได้มากที่สุดคือพิมพ์รหัสผิด ลองตรวจกับรหัสที่พิมพ์บนเอกสารแล้วลองอีกครั้ง',
    unreachableTitle: 'ตรวจสอบพาสปอร์ตนี้ไม่ได้',
    unreachableBody:
      'ติดต่อ DEEP ไม่ได้ในตอนนี้ จึงยังไม่ยืนยันและไม่ปฏิเสธพาสปอร์ตนี้ โปรดตรวจสอบการเชื่อมต่อแล้วลองอีกครั้ง',
    retry: 'ลองอีกครั้ง',
    noCodeTitle: 'ตรวจสอบพาสปอร์ตการเติบโตของ DEEP',
    noCodeBody:
      'พาสปอร์ตการเติบโตของ DEEP คือบันทึกการฝึกฝนของสมาชิก ส่งออกจากแอป DEEP เป็นไฟล์ PDF แต่ละฉบับมี QR code ที่เปิดหน้านี้พร้อมรหัสของตัวเอง สแกน QR code บนเอกสารเพื่อดูสิ่งที่ DEEP บันทึกไว้ แล้วเทียบกับฉบับพิมพ์',
  },
}
