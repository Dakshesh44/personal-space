package com.personalspace.api;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;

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
