import { test } from "node:test";
import assert from "node:assert/strict";
import {
  MOOD_NOTE_MAX,
  isFutureDayKey,
  isNoteWithinLimit,
  isValidDayKey,
  normalizeNote,
} from "../src/lib/moodDay.js";

// serialize.ts reaches mediaUrl through env.ts, which parses process.env once.
process.env.PUBLIC_BASE_URL = "https://deep.example.com";
const { serializeMoodEntry } = await import("../src/lib/serialize.js");

test("isValidDayKey accepts real calendar days", () => {
  for (const key of ["2026-10-09", "2026-01-01", "2026-12-31", "2026-02-28", "0001-01-01"]) {
    assert.equal(isValidDayKey(key), true, key);
  }
});

test("isValidDayKey follows leap years", () => {
  assert.equal(isValidDayKey("2024-02-29"), true);
  assert.equal(isValidDayKey("2000-02-29"), true);
  assert.equal(isValidDayKey("2026-02-29"), false);
  assert.equal(isValidDayKey("1900-02-29"), false);
});

test("isValidDayKey rejects impossible dates", () => {
  for (const key of ["2026-02-30", "2026-04-31", "2026-13-01", "2026-00-10", "2026-10-00", "2026-10-32"]) {
    assert.equal(isValidDayKey(key), false, key);
  }
});

test("isValidDayKey rejects the wrong shape", () => {
  for (const key of [
    "",
    "2026-1-9",
    "26-10-09",
    "2026/10/09",
    "20261009",
    "2026-10-09T00:00:00Z",
    " 2026-10-09",
    "2026-10-09\n",
    "٢٠٢٦-١٠-٠٩",
    "0000-01-01",
  ]) {
    assert.equal(isValidDayKey(key), false, JSON.stringify(key));
  }
});

test("isFutureDayKey is true only for days after today", () => {
  assert.equal(isFutureDayKey("2026-10-10", "2026-10-09"), true);
  assert.equal(isFutureDayKey("2026-10-09", "2026-10-09"), false);
  assert.equal(isFutureDayKey("2026-10-08", "2026-10-09"), false);
  assert.equal(isFutureDayKey("2027-01-01", "2026-12-31"), true);
  assert.equal(isFutureDayKey("2026-12-31", "2027-01-01"), false);
  assert.equal(isFutureDayKey("1999-01-01", "2026-10-09"), false);
});

test("normalizeNote trims and turns empty into null", () => {
  assert.equal(normalizeNote("  a few words \n"), "a few words");
  assert.equal(normalizeNote("keep\ninner  spacing"), "keep\ninner  spacing");
  assert.equal(normalizeNote(""), null);
  assert.equal(normalizeNote("   \n\t "), null);
  assert.equal(normalizeNote(null), null);
  assert.equal(normalizeNote(undefined), null);
});

test("isNoteWithinLimit allows exactly 1000 characters and no more", () => {
  assert.equal(isNoteWithinLimit("a".repeat(MOOD_NOTE_MAX)), true);
  assert.equal(isNoteWithinLimit("a".repeat(MOOD_NOTE_MAX + 1)), false);
});

test("isNoteWithinLimit counts an emoji once and Thai by character", () => {
  assert.equal(isNoteWithinLimit("😊".repeat(MOOD_NOTE_MAX)), true);
  assert.equal(isNoteWithinLimit("😊".repeat(MOOD_NOTE_MAX + 1)), false);
  assert.equal(isNoteWithinLimit("ก".repeat(MOOD_NOTE_MAX)), true);
});

test("serializeMoodEntry projects only the wire fields", () => {
  const row = {
    id: "e1",
    userId: "u1",
    dayKey: "2026-10-09",
    tone: "light" as const,
    note: "slow morning",
    createdAt: new Date("2026-10-09T01:00:00.000Z"),
    updatedAt: new Date("2026-10-09T02:30:00.000Z"),
  };
  assert.deepEqual(serializeMoodEntry(row), {
    dayKey: "2026-10-09",
    tone: "light",
    note: "slow morning",
    updatedAt: "2026-10-09T02:30:00.000Z",
  });
  assert.equal(serializeMoodEntry({ ...row, note: null }).note, null);
});
