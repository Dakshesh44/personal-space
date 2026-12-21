package com.personalspace.api;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = {
    "spring.datasource.url=jdbc:sqlite:./target/test-personal-space.sqlite3",
    "personal-space.api-key=test-key"
})
class ApiContractTest {
    @Value("${local.server.port}") int port;
    private final HttpClient http = HttpClient.newHttpClient();

    @Test
    void healthIsPublicAndUsesFlutterContract() throws Exception {
        HttpResponse<String> response = request("GET", "/api/v1/health", null, null);
        assertEquals(200, response.statusCode());
        assertTrue(response.body().contains("\"status\":\"ok\""));
        assertTrue(response.body().contains("\"service\":\"personal-space-local\""));
    }

    @Test
    void resourceRoutesRequireKeyAndCreateTask() throws Exception {
        assertEquals(401, request("GET", "/api/v1/tasks", null, null).statusCode());
        HttpResponse<String> response = request("POST", "/api/v1/tasks", "test-key",
                "{\"title\":\"Review notes\",\"status\":\"pending\"}");
        assertEquals(201, response.statusCode());
        assertTrue(response.body().contains("\"title\":\"Review notes\""));
        assertTrue(response.body().contains("\"id\":"));
    }

    @Test
    void rejectsUnknownResourcesAndUnsupportedFields() throws Exception {
        HttpResponse<String> unknown = request("GET", "/api/v1/unknown", "test-key", null);
        HttpResponse<String> invalid = request("POST", "/api/v1/tasks", "test-key",
                "{\"title\":\"Task\",\"surprise\":true}");
        assertEquals(404, unknown.statusCode());
        assertEquals(400, invalid.statusCode());
    }

    @Test
    void healthAndStudyResourcesLoadForAnalytics() throws Exception {
        String timestamp = java.time.Instant.now().toString();
        HttpResponse<String> health = request("POST", "/api/v1/health-logs", "test-key",
                "{\"metric\":\"Sleep\",\"logged_at\":\"" + timestamp + "\",\"value\":7.5,\"unit\":\"hours\"}");
        HttpResponse<String> study = request("POST", "/api/v1/study", "test-key",
                "{\"subject\":\"Java API test\",\"started_at\":\"" + timestamp + "\",\"duration_minutes\":45}");
        HttpResponse<String> summary = request("GET", "/api/v1/analytics/study-dashboard?days=7", "test-key", null);

        assertEquals(201, health.statusCode());
        assertEquals(201, study.statusCode());
        assertEquals(200, summary.statusCode());
        assertTrue(summary.body().contains("\"focus_minutes\":"));
        assertTrue(summary.body().contains("Java API test"));
    }

    @Test
    void dailyToolsAndHabitLogsRoundTrip() throws Exception {
        String today = java.time.LocalDate.now().toString();
        HttpResponse<String> expense = request("POST", "/api/v1/expenses", "test-key",
                "{\"title\":\"Lunch\",\"amount\":180,\"spent_at\":\"" + today + "\"}");
        HttpResponse<String> invalidExpense = request("POST", "/api/v1/expenses", "test-key",
                "{\"title\":\"Invalid\",\"amount\":0,\"spent_at\":\"" + today + "\"}");
        HttpResponse<String> shopping = request("POST", "/api/v1/shopping_items", "test-key",
                "{\"title\":\"Oats\",\"quantity\":\"1 pack\"}");
        HttpResponse<String> habit = request("POST", "/api/v1/habits", "test-key",
                "{\"name\":\"Read\",\"cadence\":\"daily\"}");

        assertEquals(201, expense.statusCode());
        assertEquals(400, invalidExpense.statusCode());
        assertEquals(201, shopping.statusCode());
        assertEquals(201, habit.statusCode());

        Matcher idMatcher = Pattern.compile("\"id\":\"([^\"]+)\"").matcher(habit.body());
        assertTrue(idMatcher.find(), habit.body());
        String habitId = idMatcher.group(1);
        HttpResponse<String> log = request("POST", "/api/v1/habits/" + habitId + "/logs", "test-key",
                "{\"habit_id\":\"" + habitId + "\",\"completed_at\":\"" + java.time.Instant.now() + "\"}");
        HttpResponse<String> streak = request("GET", "/api/v1/habits/" + habitId + "/streak", "test-key", null);

        assertEquals(201, log.statusCode());
        assertEquals(200, streak.statusCode());
        assertTrue(streak.body().contains("\"current_streak\":1"));

        assertEquals(200, request("DELETE", "/api/v1/habits/" + habitId, "test-key", null).statusCode());
        assertEquals(404, request("GET", "/api/v1/habits/" + habitId + "/logs", "test-key", null).statusCode());
    }

    private String id(HttpResponse<String> response) {
        assertTrue(response.statusCode() == 200 || response.statusCode() == 201, response.body());
        var match = Pattern.compile("\"id\":\"([^\"]+)\"").matcher(response.body());
        assertTrue(match.find(), response.body());
        return match.group(1);
    }

    @Test
    void planningProgressAndRecoveryRoundTrip() throws Exception {
        String day = java.time.LocalDate.now().toString();
        String goal = id(request("POST", "/api/v1/goals", "test-key", "{\"title\":\"Study contract\",\"period\":\"monthly\"}"));
        String progress = "/api/v1/goals/" + goal + "/progress?today=" + day;
        assertEquals(200, request("GET", progress, "test-key", null).statusCode());
        var activity = request("POST", "/api/v1/goals/" + goal + "/activities", "test-key",
                "{\"activity\":\"Study\",\"activity_date\":\"" + day + "\",\"occurred_at\":\"" + day + "T09:00:00Z\",\"category\":\"goal_checkin\"}");
        assertEquals(200, activity.statusCode(), activity.body());
        assertTrue(request("GET", progress, "test-key", null).body().contains("\"current_streak\":1"));
        assertEquals(200, request("GET", "/api/v1/goals/" + goal + "/overview", "test-key", null).statusCode());
        var generated = request("POST", "/api/v1/roadmaps/generate", "test-key",
                "{\"goal_id\":\"" + goal + "\",\"title\":\"Study roadmap\",\"start_date\":\"" + day +
                "\",\"target_date\":\"" + java.time.LocalDate.now().plusDays(2) + "\",\"topics\":\"Arrays; Java\"}");
        assertEquals(200, generated.statusCode(), generated.body());
        var match = Pattern.compile("\"id\":\"([^\"]+)\"").matcher(generated.body());
        assertTrue(match.find(), generated.body());
        String roadmap = match.group(1);
        var detail = request("GET", "/api/v1/roadmaps/" + roadmap, "test-key", null);
        assertEquals(200, detail.statusCode(), detail.body());
        assertTrue(detail.body().contains("Arrays"));
        assertEquals(200, request("POST", "/api/v1/roadmaps/" + roadmap + "/recovery", "test-key", "{\"action\":\"pause\"}").statusCode());
        assertEquals(200, request("GET", "/api/v1/progress/today?today=" + day, "test-key", null).statusCode());
        assertEquals(200, request("GET", "/api/v1/analytics/weekly/" + day, "test-key", null).statusCode());
        assertEquals(200, request("GET", "/api/v1/search?q=Study", "test-key", null).statusCode());
        assertEquals(200, request("DELETE", "/api/v1/roadmaps/" + roadmap, "test-key", null).statusCode());
    }

    @Test
    void remindersSubtasksAndExamTopicsRoundTrip() throws Exception {
        String reminder = id(request("POST", "/api/v1/reminders", "test-key",
                "{\"title\":\"Read\",\"remind_at\":\"2026-12-21T09:00:00Z\"}"));
        assertEquals(200, request("POST", "/api/v1/reminders/" + reminder + "/snooze?minutes=10", "test-key", null).statusCode());
        var dismissed = request("POST", "/api/v1/reminders/" + reminder + "/dismiss", "test-key", null);
        assertEquals(200, dismissed.statusCode(), dismissed.body());
        assertTrue(dismissed.body().contains("\"enabled\":false"));
        String task = id(request("POST", "/api/v1/tasks", "test-key", "{\"title\":\"Read chapter\"}"));
        id(request("POST", "/api/v1/tasks/" + task + "/subtasks", "test-key", "{\"title\":\"Chapter one\"}"));
        assertEquals(200, request("GET", "/api/v1/tasks/" + task + "/subtasks", "test-key", null).statusCode());
        String exam = id(request("POST", "/api/v1/exams", "test-key", "{\"title\":\"Java exam\"}"));
        id(request("POST", "/api/v1/exams/" + exam + "/topics", "test-key", "{\"title\":\"OOP\"}"));
        assertEquals(200, request("GET", "/api/v1/exams/" + exam + "/topics", "test-key", null).statusCode());
    }

    @Test
    void activitySummaryAndPreferencesLoad() throws Exception {
        String day = java.time.LocalDate.now().toString();
        assertEquals(200, request("GET", "/api/v1/activity/summary?start=" + day + "&end=" + day, "test-key", null).statusCode());
        assertEquals(200, request("GET", "/api/v1/browser-activity/control", "test-key", null).statusCode());
        assertEquals(200, request("PUT", "/api/v1/activity/categories", "test-key",
                "{\"kind\":\"app\",\"value\":\"Editor\",\"category\":\"Productivity\"}").statusCode());
        assertEquals(200, request("DELETE", "/api/v1/activity/categories?kind=app&value=Editor", "test-key", null).statusCode());
    }

    private HttpResponse<String> request(String method, String path, String key, String body)
            throws Exception {
        HttpRequest.Builder builder = HttpRequest.newBuilder(
                URI.create("http://127.0.0.1:" + port + path));
        if (key != null) builder.header("X-API-Key", key);
        if (body == null) builder.method(method, HttpRequest.BodyPublishers.noBody());
        else builder.header("Content-Type", "application/json")
                .method(method, HttpRequest.BodyPublishers.ofString(body));
        return http.send(builder.build(), HttpResponse.BodyHandlers.ofString());
    }
}
