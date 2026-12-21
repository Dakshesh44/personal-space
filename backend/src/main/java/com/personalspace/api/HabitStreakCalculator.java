package com.personalspace.api;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.util.Set;

final class HabitStreakCalculator {
    private HabitStreakCalculator() {}

    static boolean isScheduled(LocalDate date, String cadence) {
        return switch (cadence == null ? "daily" : cadence.toLowerCase()) {
            case "weekdays" -> date.getDayOfWeek().getValue() <= DayOfWeek.FRIDAY.getValue();
            case "weekends" -> date.getDayOfWeek() == DayOfWeek.SATURDAY ||
                    date.getDayOfWeek() == DayOfWeek.SUNDAY;
            default -> true;
        };
    }

    static LocalDate previousScheduled(LocalDate date, String cadence) {
        LocalDate previous = date.minusDays(1);
        while (!isScheduled(previous, cadence)) previous = previous.minusDays(1);
        return previous;
    }

    static int currentStreak(Set<LocalDate> completedDays, Set<LocalDate> failedDays,
                             LocalDate today, String cadence) {
        LocalDate start = isScheduled(today, cadence) &&
                (completedDays.contains(today) || failedDays.contains(today))
                ? today
                : previousScheduled(today, cadence);
        int streak = 0;
        while (completedDays.contains(start)) {
            streak++;
            start = previousScheduled(start, cadence);
        }
        return streak;
    }

    static int longestStreak(Set<LocalDate> completedDays, String cadence) {
        int longest = 0;
        int streak = 0;
        LocalDate previous = null;
        for (LocalDate day : completedDays.stream().sorted().toList()) {
            if (previous != null && previousScheduled(day, cadence).equals(previous)) streak++;
            else streak = 1;
            longest = Math.max(longest, streak);
            previous = day;
        }
        return longest;
    }
}
