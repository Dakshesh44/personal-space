package com.personalspace.api;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1/analytics")
public class AnalyticsController {
    private final JdbcTemplate jdbc;

    public AnalyticsController(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @GetMapping("/study-dashboard")
    public Map<String, Object> studyDashboard(@RequestParam(defaultValue = "28") int days) {
        if (days < 1 || days > 365) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "days must be between 1 and 365");
        }

        LocalDate start = LocalDate.now().minusDays(days - 1L);
        List<Map<String, Object>> daily = jdbc.queryForList("""
                WITH RECURSIVE calendar(day) AS (
                    SELECT date(?)
                    UNION ALL
                    SELECT date(day, '+1 day') FROM calendar WHERE day < date(?)
                ),
                focus AS (
                    SELECT date(started_at) AS day, SUM(duration_minutes) AS minutes
                    FROM study_sessions
                    WHERE date(started_at) BETWEEN date(?) AND date(?)
                    GROUP BY date(started_at)
                ),
                completed AS (
                    SELECT date(updated_at) AS day, COUNT(*) AS actions
                    FROM tasks
                    WHERE status = 'completed' AND date(updated_at) BETWEEN date(?) AND date(?)
                    GROUP BY date(updated_at)
                )
                SELECT calendar.day AS date,
                       COALESCE(focus.minutes, 0) AS focus_minutes,
                       0 AS goal_minutes,
                       COALESCE(completed.actions, 0) AS completed_actions
                FROM calendar
                LEFT JOIN focus ON focus.day = calendar.day
                LEFT JOIN completed ON completed.day = calendar.day
                ORDER BY calendar.day
                """, start.toString(), LocalDate.now().toString(), start.toString(), LocalDate.now().toString(),
                start.toString(), LocalDate.now().toString());

        int focusMinutes = 0;
        int completedActions = 0;
        int streak = 0;
        for (Map<String, Object> row : daily) {
            int focus = number(row.get("focus_minutes"));
            int completed = number(row.get("completed_actions"));
            focusMinutes += focus;
            completedActions += completed;
            if (focus > 0 || completed > 0) streak++;
            else streak = 0;
        }

        List<Map<String, Object>> subjects = jdbc.queryForList("""
                SELECT subject, SUM(duration_minutes) AS minutes
                FROM study_sessions
                WHERE date(started_at) BETWEEN date(?) AND date(?)
                GROUP BY subject ORDER BY minutes DESC LIMIT 10
                """, start.toString(), LocalDate.now().toString());

        return Map.of(
                "focus_minutes", focusMinutes,
                "completed_actions", completedActions,
                "study_streak", streak,
                "daily", daily,
                "subjects", subjects);
    }

    private int number(Object value) {
        if (value instanceof Number number) return number.intValue();
        try { return Integer.parseInt(Objects.toString(value, "0")); }
        catch (NumberFormatException ignored) { return 0; }
    }
}
