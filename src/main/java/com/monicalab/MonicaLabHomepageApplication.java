package com.monicalab;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;

// 관리자 인증은 AdminAuthController/AdminService가 DB 관리자 계정으로 직접 처리하므로
// Spring Boot 기본 inMemoryUserDetailsManager(자동 생성 user 계정·개발용 비밀번호)는 사용하지 않는다.
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
public class MonicaLabHomepageApplication {

	public static void main(String[] args) {
		SpringApplication.run(MonicaLabHomepageApplication.class, args);
	}

}
