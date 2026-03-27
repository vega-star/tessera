package io.panoptes;

public final class App {
    private App() {
    }

    public static String greeting() {
        return "Panoptes Java pipeline is running.";
    }

    public static void main(String[] args) {
        System.out.println(greeting());
    }
}
