package io.panoptes;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class MathServiceTest {

    @Test
    void factorial_zero() {
        assertEquals(1, MathService.factorial(0));
    }

    @Test
    void factorial_positive() {
        assertEquals(120, MathService.factorial(5));
        assertEquals(3628800, MathService.factorial(10));
    }

    @Test
    void factorial_negativeThrows() {
        assertThrows(IllegalArgumentException.class, () -> MathService.factorial(-1));
    }

    @Test
    void isPrime_primes() {
        assertTrue(MathService.isPrime(2));
        assertTrue(MathService.isPrime(3));
        assertTrue(MathService.isPrime(17));
        assertTrue(MathService.isPrime(97));
    }

    @Test
    void isPrime_nonPrimes() {
        assertFalse(MathService.isPrime(0));
        assertFalse(MathService.isPrime(1));
        assertFalse(MathService.isPrime(4));
        assertFalse(MathService.isPrime(100));
    }

    @Test
    void clamp_withinRange() {
        assertEquals(5, MathService.clamp(5, 0, 10));
    }

    @Test
    void clamp_belowMin() {
        assertEquals(0, MathService.clamp(-5, 0, 10));
    }

    @Test
    void clamp_aboveMax() {
        assertEquals(10, MathService.clamp(15, 0, 10));
    }

    @Test
    void clamp_invalidRangeThrows() {
        assertThrows(IllegalArgumentException.class, () -> MathService.clamp(5, 10, 0));
    }

    @Test
    void gcd_basicCases() {
        assertEquals(6, MathService.gcd(12, 18));
        assertEquals(1, MathService.gcd(7, 13));
        assertEquals(5, MathService.gcd(0, 5));
    }

    @Test
    void gcd_negativeInputs() {
        assertEquals(4, MathService.gcd(-8, 12));
    }

    @Test
    void fibonacci_baseCase() {
        assertEquals(0, MathService.fibonacci(0));
        assertEquals(1, MathService.fibonacci(1));
    }

    @Test
    void fibonacci_sequence() {
        assertEquals(55, MathService.fibonacci(10));
        assertEquals(144, MathService.fibonacci(12));
    }

    @Test
    void fibonacci_negativeThrows() {
        assertThrows(IllegalArgumentException.class, () -> MathService.fibonacci(-1));
    }
}
