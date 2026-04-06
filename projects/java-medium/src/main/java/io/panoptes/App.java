package io.panoptes;

public final class App {

    private App() {}

    public static void main(String[] args) {
        System.out.println("Panoptes Java-Medium pipeline is running.");

        UserService svc = new UserService();
        int id = svc.createUser("Alice", "alice@example.com");
        svc.findById(id).ifPresent(u -> System.out.println("Created user: " + u.name()));

        System.out.println("10! = " + MathService.factorial(10));
        System.out.println("fib(10) = " + MathService.fibonacci(10));
    }
}
