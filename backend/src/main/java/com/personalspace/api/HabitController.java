package com.personalspace.api;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.time.*;
import java.time.format.DateTimeParseException;
import java.util.*;

@RestController
@RequestMapping("/api/v1/habits")
public class HabitController {
    private final JdbcTemplate jdbc;

    public HabitController(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @GetMapping("/{habitId}/logs")
    public List<Map<String, Object>> logs(@PathVariable String habitId) {
        requireHabit(habitId);
        return jdbc.queryForList(
                "SELECT * FROM habit_logs WHERE habit_id = ? ORDER BY completed_at DESC",
                habitId);
    }

    @PostMapping("/{habitId}/logs")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> log(@PathVariable String habitId,
                                   @RequestBody Map<String, Object> body) {
        requireHabit(habitId);
        if (!habitId.equals(Objects.toString(body.get("habit_id"), ""))) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "habit_id does not match path");
        }
        String completedAt = Objects.toString(body.get("completed_at"), "").trim();
        if (completedAt.isBlank()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "completed_at is required");
        }
        String note = body.get("note") == null ? null : body.get("note").toString();
        String id = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO habit_logs (id, habit_id, completed_at, note) VALUES (?, ?, ?, ?)",
                id, habitId, completedAt, note);
        return jdbc.queryForMap("SELECT * FROM habit_logs WHERE id = ?", id);
    }

    @GetMapping("/{habitId}/streak")
    public Map<String, Object> streak(@PathVariable String habitId) {
        requireHabit(habitId);
        String cadence = jdbc.queryForObject(
                "SELECT cadence FROM habits WHERE id = ?", String.class, habitId);
        Set<LocalDate> days = new HashSet<>();
        Set<LocalDate> failedDays = new HashSet<>();
        for (Map<String, Object> row : jdbc.queryForList(
                "SELECT completed_at, note FROM habit_logs WHERE habit_id = ? ORDER BY completed_at DESC",
                habitId)) {
            String note = Objects.toString(row.get("note"), "");
            LocalDate day = dateOf(row.get("completed_at"));
            if (day == null || !HabitStreakCalculator.isScheduled(day, cadence)) continue;
            if (note.startsWith("__FAILED__:")) failedDays.add(day);
            else days.add(day);
        }

        LocalDate today = LocalDate.now();
        int longest = HabitStreakCalculator.longestStreak(days, cadence);
        int current = HabitStreakCalculator.currentStreak(days, failedDays, today, cadence);
        return Map.of(
                "habit_id", habitId,
                "current_streak", current,
                "longest_streak", longest,
                "completed_days", days.size());
    }

    private void requireHabit(String habitId) {
        if (jdbc.queryForList("SELECT id FROM habits WHERE id = ?", habitId).isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Habit not found");
        }
    }

    private LocalDate dateOf(Object value) {
        if (value == null) return null;
        String text = value.toString().trim();
        try {
            return Instant.parse(text).atZone(ZoneId.systemDefault()).toLocalDate();
        } catch (DateTimeParseException ignored) {
            try {
                return OffsetDateTime.parse(text).atZoneSameInstant(ZoneId.systemDefault()).toLocalDate();
            } catch (DateTimeParseException ignoredAgain) {
                try {
                    return LocalDateTime.parse(text.replace(' ', 'T')).toLocalDate();
                } catch (DateTimeParseException ignoredLast) {
                    try {
                        return LocalDate.parse(text);
                    } catch (DateTimeParseException invalid) {
                        return null;
                    }
                }
            }
        }
    }
}
