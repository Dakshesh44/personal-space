package com.personalspace.api;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api/v1/distractions")
public class DistractionController {
    private final JdbcTemplate jdbc;

    public DistractionController(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @DeleteMapping
    @ResponseStatus(HttpStatus.OK)
    public Map<String, Object> clear() {
        int deleted = jdbc.update("DELETE FROM distraction_logs");
        return Map.of("deleted", true, "count", deleted);
    }
}
