package dev.romulojr.booking;

import org.springframework.boot.SpringApplication;

public class TestRentalBookingApiApplication {

	public static void main(String[] args) {
		SpringApplication.from(RentalBookingApiApplication::main).with(TestcontainersConfiguration.class).run(args);
	}

}
