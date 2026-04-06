package io.panoptes;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

class UserServiceTest {

    private UserService svc;

    @BeforeEach
    void setUp() {
        svc = new UserService();
    }

    @Test
    void createUser_assignsSequentialIds() {
        int id1 = svc.createUser("Alice", "alice@example.com");
        int id2 = svc.createUser("Bob", "bob@example.com");
        assertEquals(1, id1);
        assertEquals(2, id2);
    }

    @Test
    void findById_returnsUser() {
        int id = svc.createUser("Alice", "alice@example.com");
        assertTrue(svc.findById(id).isPresent());
        assertEquals("Alice", svc.findById(id).get().name());
    }

    @Test
    void findById_unknownIdReturnsEmpty() {
        assertTrue(svc.findById(99).isEmpty());
    }

    @Test
    void listAll_returnsAllUsers() {
        svc.createUser("Alice", "alice@example.com");
        svc.createUser("Bob", "bob@example.com");
        List<UserService.User> users = svc.listAll();
        assertEquals(2, users.size());
    }

    @Test
    void rename_updatesName() {
        int id = svc.createUser("Alice", "alice@example.com");
        assertTrue(svc.rename(id, "Alicia"));
        assertEquals("Alicia", svc.findById(id).get().name());
    }

    @Test
    void rename_unknownIdReturnsFalse() {
        assertFalse(svc.rename(99, "Ghost"));
    }

    @Test
    void delete_removesUser() {
        int id = svc.createUser("Alice", "alice@example.com");
        assertTrue(svc.delete(id));
        assertTrue(svc.findById(id).isEmpty());
    }

    @Test
    void delete_unknownIdReturnsFalse() {
        assertFalse(svc.delete(99));
    }

    @Test
    void count_reflectsStoreSize() {
        assertEquals(0, svc.count());
        svc.createUser("Alice", "alice@example.com");
        assertEquals(1, svc.count());
        svc.createUser("Bob", "bob@example.com");
        assertEquals(2, svc.count());
    }

    @Test
    void createUser_blankNameThrows() {
        assertThrows(IllegalArgumentException.class, () -> svc.createUser("  ", "a@b.com"));
    }

    @Test
    void createUser_invalidEmailThrows() {
        assertThrows(IllegalArgumentException.class, () -> svc.createUser("Alice", "notanemail"));
    }
}
