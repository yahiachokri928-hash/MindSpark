package com.sme.discovery;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.util.Map;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

@SpringBootTest(
        webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {
                "eureka.client.register-with-eureka=false",
                "eureka.client.fetch-registry=false"
        })
class DiscoveryServerHealthTest {

    @Autowired
    private TestRestTemplate restTemplate;

    @Test
    void actuatorHealthEndpointReportsUp() {
        ResponseEntity<Map> response = restTemplate.getForEntity("/actuator/health", Map.class);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertEquals("UP", response.getBody().get("status"));
    }

    @Test
    void eurekaRegistryEndpointIsAvailable() {
        ResponseEntity<String> response = restTemplate.getForEntity("/eureka/apps", String.class);

        assertEquals(HttpStatus.OK, response.getStatusCode());
    }
}
