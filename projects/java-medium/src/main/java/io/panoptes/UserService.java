package io.panoptes;

import java.util.List;
import java.util.Optional;

/**
 * UserService — a simple in-memory user registry used to exercise the
 * build and CI pipeline with a medium-complexity class surface.
 */
public final class UserService {

    public record User(int id, String name, String email) {}

    private final java.util.Map<Integer, User> store = new java.util.LinkedHashMap<>();
    private int nextId = 1;

    /** Add a new user and return the assigned id. */
    public int createUser(String name, String email) {
        if (name == null || name.isBlank()) throw new IllegalArgumentException("name must not be blank");
        if (email == null || !email.contains("@")) throw new IllegalArgumentException("email must contain @");
        int id = nextId++;
        store.put(id, new User(id, name, email));
        return id;
    }

    /** Find a user by id. */
    public Optional<User> findById(int id) {
        return Optional.ofNullable(store.get(id));
    }

    /** Return all stored users. */
    public List<User> listAll() {
        return List.copyOf(store.values());
    }

    /** Update an existing user's name. Returns false when the id is unknown. */
    public boolean rename(int id, String newName) {
        if (newName == null || newName.isBlank()) throw new IllegalArgumentException("newName must not be blank");
        User existing = store.get(id);
        if (existing == null) return false;
        store.put(id, new User(id, newName, existing.email()));
        return true;
    }

    /** Delete a user by id. Returns false when the id is unknown. */
    public boolean delete(int id) {
        return store.remove(id) != null;
    }

    /** Count stored users. */
    public int count() {
        return store.size();
    }
}
