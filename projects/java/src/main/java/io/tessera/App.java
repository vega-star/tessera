package io.tessera;

public final class App {
    private App() {
    }

    public static String greeting() {
        return "Tessera Java pipeline is running.";
    }

    public static void main(String[] args) {
        System.out.println(greeting());
    }
}
