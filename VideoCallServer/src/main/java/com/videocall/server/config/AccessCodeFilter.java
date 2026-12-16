package com.videocall.server.config;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

/** Kiểm tra mã cả trước khi nâng cấp WebSocket lẫn khi gọi REST. */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 10)
public class AccessCodeFilter extends OncePerRequestFilter {
    private final byte[] expected;

    public AccessCodeFilter(@Value("${VIDEO_CALL_CODE:}") String code,
                            @Value("${VIDEO_CALL_INTERNET:false}") boolean internet) {
        if ((internet || !code.isEmpty()) && !code.matches("[a-zA-Z0-9_-]{16,128}")) {
            throw new IllegalArgumentException("VIDEO_CALL_CODE phải có từ 16 đến 128 ký tự A-Z, a-z, 0-9, _ hoặc -.");
        }
        expected = code.isEmpty() ? null : ("Bearer " + code).getBytes(StandardCharsets.UTF_8);
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                    FilterChain chain) throws IOException, ServletException {
        if ("GET".equalsIgnoreCase(request.getMethod()) && "/healthz".equals(request.getRequestURI())) {
            chain.doFilter(request, response);
            return;
        }
        if (expected != null) {
            response.setHeader("Cache-Control", "no-store");
            String auth = request.getHeader("Authorization");
            if (auth == null || !MessageDigest.isEqual(expected, auth.getBytes(StandardCharsets.UTF_8))) {
                response.setStatus(HttpServletResponse.SC_UNAUTHORIZED);
                return;
            }
        }
        chain.doFilter(request, response);
    }
}
