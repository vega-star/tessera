package io.panoptes;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

class AppTest {
    @Test
    void greetingIsExpected() {
        assertEquals("Panoptes Java pipeline is running.", App.greeting());
    }
}
