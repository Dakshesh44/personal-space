package com.personalspace.api;

import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;

class HabitStreakCalculatorTest {
    @Test
    void weekdayStreakSkipsSaturdayAndSunday() {
        Set<LocalDate> completed = Set.of(
                LocalDate.parse("2026-01-08"),
                LocalDate.parse("2026-01-09"),
                LocalDate.parse("2026-01-12"));

        assertEquals(3, HabitStreakCalculator.longestStreak(completed, "weekdays"));
        assertEquals(3, HabitStreakCalculator.currentStreak(
                completed,
                Set.of(),
                LocalDate.parse("2026-01-13"),
                "weekdays"));
        assertEquals(LocalDate.parse("2026-01-09"), HabitStreakCalculator.previousScheduled(
                LocalDate.parse("2026-01-12"), "weekdays"));
    }

    @Test
    void weekendStreakSkipsWeekdays() {
        Set<LocalDate> completed = Set.of(
                LocalDate.parse("2026-01-10"),
                LocalDate.parse("2026-01-11"),
                LocalDate.parse("2026-01-09"));

        assertEquals(2, HabitStreakCalculator.longestStreak(completed, "weekends"));
        assertEquals(2, HabitStreakCalculator.currentStreak(
                completed,
                Set.of(),
                LocalDate.parse("2026-01-12"),
                "weekends"));
        assertEquals(LocalDate.parse("2026-01-11"), HabitStreakCalculator.previousScheduled(
                LocalDate.parse("2026-01-12"), "weekends"));
    }

    @Test
    void aMissOnAScheduledDayEndsTheCurrentStreak() {
        LocalDate yesterday = LocalDate.parse("2026-01-12");
        LocalDate today = LocalDate.parse("2026-01-13");

        assertEquals(0, HabitStreakCalculator.currentStreak(
                Set.of(yesterday), Set.of(today), today, "weekdays"));
    }

    @Test
    void dailyStreakStillCountsEveryDay() {
        Set<LocalDate> completed = Set.of(
                LocalDate.parse("2026-01-10"),
                LocalDate.parse("2026-01-11"),
                LocalDate.parse("2026-01-12"));

        assertEquals(3, HabitStreakCalculator.longestStreak(completed, "daily"));
    }
}
