package com.personalspace.api;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.time.*;
import java.time.temporal.ChronoUnit;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class ActivityController {
    private final JdbcTemplate jdbc;
    private static final List<String> CATEGORIES = List.of("Study", "Entertainment", "Productivity", "Personal", "Finance", "Social", "Other");
    public ActivityController(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    @GetMapping("/browser-activity/control")
    public Map<String, Object> control() {
        var values = jdbc.queryForList("SELECT enabled FROM activity_preferences WHERE id='browser'");
        return Map.of("enabled", !values.isEmpty() && ((Number)values.getFirst().get("enabled")).intValue() != 0);
    }
    @PutMapping("/browser-activity/control")
    public Map<String, Object> setControl(@RequestBody Map<String, Object> body) {
        if (!(body.get("enabled") instanceof Boolean enabled))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Enabled must be a boolean");
        jdbc.update("INSERT INTO activity_preferences(id,enabled) VALUES('browser',?) ON CONFLICT(id) DO UPDATE SET enabled=excluded.enabled", enabled ? 1 : 0);
        return Map.of("enabled", enabled);
    }
    @DeleteMapping("/browser-activity")
    public Map<String, Object> clearBrowser() {
        // This backend does not collect browser segments yet.
        return Map.of("deleted", 0);
    }
    @GetMapping("/activity/categories")
    public Map<String, Object> categories() {
        return Map.of("categories", CATEGORIES, "overrides", jdbc.queryForList("SELECT * FROM activity_category_overrides"));
    }
    @PutMapping("/activity/categories")
    public Map<String, Object> category(@RequestBody Map<String, Object> body) {
        String kind = Objects.toString(body.get("kind"), "");
        String value = Objects.toString(body.get("value"), "").trim().toLowerCase(Locale.ROOT);
        String category = Objects.toString(body.get("category"), "");
        if (!Set.of("app", "domain").contains(kind) || value.isEmpty() || !CATEGORIES.contains(category))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid activity category");
        jdbc.update("INSERT INTO activity_category_overrides(kind,value,category) VALUES(?,?,?) ON CONFLICT(kind,value) DO UPDATE SET category=excluded.category", kind, value, category);
        return Map.of("kind", kind, "value", value, "category", category);
    }
    @DeleteMapping("/activity/categories")
    public Map<String, Object> reset(@RequestParam String kind, @RequestParam String value) {
        jdbc.update("DELETE FROM activity_category_overrides WHERE kind=? AND value=?", kind, value.toLowerCase(Locale.ROOT));
        return Map.of("reset", true);
    }
    private String classify(String app, String stored) {
        String s = (app + " " + stored).toLowerCase(Locale.ROOT);
        if (s.contains("study") || s.contains("leetcode") || s.contains("course")) return "Study";
        if (s.contains("video") || s.contains("entertainment") || s.contains("netflix") || s.contains("game")) return "Entertainment";
        if (s.contains("engineering") || s.contains("code.exe") || s.contains("terminal")) return "Productivity";
        if (s.contains("personal") || s.contains("browsing")) return "Personal";
        return "Other";
    }
    @GetMapping("/activity/summary")
    public Map<String, Object> summary(@RequestParam String start, @RequestParam String end,
            @RequestParam(defaultValue="0") int timezone_offset_minutes,
            @RequestParam(required=false) String browser, @RequestParam(required=false) String profile_id,
            @RequestParam(required=false) String category) {
        LocalDate first, last;
        try { first = LocalDate.parse(start); last = LocalDate.parse(end); }
        catch (Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid date"); }
        long count = ChronoUnit.DAYS.between(first, last);
        if (count < 0 || count > 366 || Math.abs((long)timezone_offset_minutes) > 840)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid date range");
        var days = new LinkedHashMap<String, Map<String, Object>>();
        var hours = new ArrayList<Map<String, Object>>();
        for (int i=0; i<=count; i++) {
            String day = first.plusDays(i).toString();
            days.put(day, new LinkedHashMap<>(Map.of("date", day, "applications", 0, "websites", 0)));
        }
        for (int i=0; i<24; i++) hours.add(new LinkedHashMap<>(Map.of("hour", i, "applications", 0, "websites", 0)));
        var overrides = new HashMap<String, String>();
        for (var row : jdbc.queryForList("SELECT * FROM activity_category_overrides WHERE kind='app'"))
            overrides.put(row.get("value").toString(), row.get("category").toString());
        var apps = new LinkedHashMap<String, Map<String, Object>>();
        var categories = new HashMap<String, Integer>();
        int total = 0;
        for (var row : jdbc.queryForList("SELECT * FROM distraction_logs")) {
            String app = Objects.toString(row.get("app_name"), "Other app");
            if (Set.of("chrome.exe","msedge.exe","brave.exe","firefox.exe","opera.exe","vivaldi.exe").contains(app.toLowerCase(Locale.ROOT))) continue;
            String group = overrides.getOrDefault(app.toLowerCase(Locale.ROOT), classify(app, Objects.toString(row.get("category"), "")));
            if (category != null && !category.equalsIgnoreCase(group)) continue;
            try {
                var instant = OffsetDateTime.parse(row.get("started_at").toString()).toInstant();
                var local = instant.atOffset(ZoneOffset.ofTotalSeconds(timezone_offset_minutes * 60));
                var day = days.get(local.toLocalDate().toString());
                if (day == null) continue;
                int seconds = row.get("duration_seconds") instanceof Number n ? n.intValue() :
                        row.get("duration_minutes") instanceof Number n ? n.intValue()*60 : 0;
                seconds = Math.max(0, seconds); total += seconds;
                day.put("applications", (int)day.get("applications")+seconds);
                var hour = hours.get(local.getHour()); hour.put("applications", (int)hour.get("applications")+seconds);
                String key = app + "|" + group;
                var item = apps.computeIfAbsent(key, k -> new LinkedHashMap<>(Map.of("app", app, "category", group, "seconds", 0)));
                item.put("seconds", (int)item.get("seconds")+seconds);
                categories.merge(group, seconds, Integer::sum);
            } catch (Exception ignored) {}
        }
        var categoryRows = new ArrayList<Map<String, Object>>();
        categories.forEach((k,v) -> categoryRows.add(Map.of("category", k, "seconds", v)));
        var result = new LinkedHashMap<String, Object>();
        result.put("start", start); result.put("end", end); result.put("total_seconds", total);
        result.put("application_seconds", total); result.put("website_seconds", 0);
        result.put("browser_tracking_enabled", control().get("enabled"));
        result.put("by_day", days.values()); result.put("by_hour", hours);
        result.put("applications", apps.values()); result.put("by_category", categoryRows);
        for (String key : List.of("by_browser","by_profile","by_domain","by_domain_category","available_profiles")) result.put(key, List.of());
        return result;
    }
}
