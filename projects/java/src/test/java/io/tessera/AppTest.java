package io.tessera;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

class AppTest {
    @Test
    void greetingIsExpected() {
        assertEquals("Tessera Java pipeline is running.", App.greeting());
    }
}
