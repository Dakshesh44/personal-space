package com.personalspace.api;

import com.personalspace.service.RecordService;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/v1")
public class ResourceController {
    private final RecordService records;
    public ResourceController(RecordService records) { this.records = records; }

    @GetMapping("/{resource}")
    public List<Map<String, Object>> list(@PathVariable String resource,
            @RequestParam(defaultValue = "100") int limit) {
        return records.list(resource, limit);
    }
    @GetMapping("/{resource}/{id}")
    public Map<String, Object> get(@PathVariable String resource, @PathVariable String id) {
        return records.get(resource, id);
    }
    @PostMapping("/{resource}")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> create(@PathVariable String resource, @RequestBody Map<String, Object> body) {
        return records.create(resource, body);
    }
    @PatchMapping("/{resource}/{id}")
    public Map<String, Object> update(@PathVariable String resource, @PathVariable String id,
                                      @RequestBody Map<String, Object> body) {
        return records.update(resource, id, body);
    }
    @DeleteMapping("/{resource}/{id}")
    public Map<String, Object> delete(@PathVariable String resource, @PathVariable String id) {
        return records.delete(resource, id);
    }
}
