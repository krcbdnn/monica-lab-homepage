package com.monicalab.config;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.monicalab.admin.entity.Admin;
import com.monicalab.admin.repository.AdminRepository;
import com.monicalab.admin.service.AdminService;
import com.monicalab.support.AbstractIntegrationTest;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.condition.ConditionEvaluationReport;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

// Spring Boot 기본 UserDetailsServiceAutoConfiguration을 제외해도
// DB 관리자 세션 인증·권한 정책이 그대로 유지되는지 확인하는 회귀 테스트.
@AutoConfigureMockMvc
class UserDetailsServiceAutoConfigurationExclusionTest extends AbstractIntegrationTest {

    private static final String TEST_LOGIN_ID = "udsac-exclusion-admin";
    private static final String TEST_PASSWORD = "Passw0rd1";

    @Autowired
    private ConfigurableApplicationContext applicationContext;

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private AdminService adminService;

    @Autowired
    private AdminRepository adminRepository;

    @BeforeEach
    void seedTestAdmin() {
        adminService.createInitialAdminIfAbsent(TEST_LOGIN_ID, TEST_PASSWORD, "제외테스트관리자");
    }

    @Test
    void defaultInMemoryUserDetailsManagerIsNotCreated() {
        assertThat(applicationContext.containsBean("inMemoryUserDetailsManager")).isFalse();
        assertThat(applicationContext.getBeansOfType(UserDetailsService.class)).isEmpty();
    }

    @Test
    void userDetailsServiceAutoConfigurationIsExcluded() {
        ConditionEvaluationReport report = ConditionEvaluationReport.get(applicationContext.getBeanFactory());

        assertThat(report.getExclusions()).contains(UserDetailsServiceAutoConfiguration.class.getName());
    }

    @Test
    void customSecurityFilterChainIsStillRegistered() {
        assertThat(applicationContext.getBeansOfType(SecurityFilterChain.class))
                .containsOnlyKeys("securityFilterChain");
    }

    @Test
    void publicPathStaysPermitAllWithoutAuthentication() throws Exception {
        MvcResult result = mockMvc.perform(get("/")).andReturn();

        assertThat(result.getResponse().getStatus()).isNotIn(401, 403);
    }

    @Test
    void httpBasicCredentialsForDefaultUserDoNotAuthenticate() throws Exception {
        String basic = Base64.getEncoder()
                .encodeToString("user:anything".getBytes(StandardCharsets.UTF_8));

        mockMvc.perform(get("/api/admin/me").header(HttpHeaders.AUTHORIZATION, "Basic " + basic))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void dbAdminLoginStoresSecurityContextInSessionAndLogoutRemovesIt() throws Exception {
        Admin admin = adminRepository.findByLoginId(TEST_LOGIN_ID).orElseThrow();

        MvcResult loginResult = mockMvc.perform(post("/api/admin/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginJson(TEST_LOGIN_ID, TEST_PASSWORD)))
                .andExpect(status().isOk())
                .andReturn();

        MockHttpSession session = (MockHttpSession) loginResult.getRequest().getSession(false);
        assertThat(session).isNotNull();

        Object stored = session.getAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY);
        assertThat(stored).isInstanceOf(SecurityContext.class);
        SecurityContext context = (SecurityContext) stored;
        assertThat(context.getAuthentication()).isNotNull();
        assertThat(context.getAuthentication().getPrincipal()).isEqualTo(admin.getId());
        assertThat(context.getAuthentication().getAuthorities())
                .extracting(GrantedAuthority::getAuthority)
                .containsExactly("ROLE_ADMIN");

        mockMvc.perform(get("/api/admin/files").session(session))
                .andExpect(status().isOk());

        mockMvc.perform(post("/api/admin/logout").session(session).with(csrf()))
                .andExpect(status().isOk());

        assertThat(session.isInvalid()).isTrue();
    }

    @Test
    void wrongPasswordDoesNotAuthenticateEvenWithoutDefaultUserDetailsService() throws Exception {
        MvcResult result = mockMvc.perform(post("/api/admin/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginJson(TEST_LOGIN_ID, "WrongPass1")))
                .andExpect(status().isUnauthorized())
                .andReturn();

        MockHttpSession session = (MockHttpSession) result.getRequest().getSession(false);
        if (session != null) {
            assertThat(session.getAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY))
                    .isNull();
        }
    }

    private String loginJson(String loginId, String password) {
        return "{\"loginId\":\"" + loginId + "\",\"password\":\"" + password + "\"}";
    }
}
