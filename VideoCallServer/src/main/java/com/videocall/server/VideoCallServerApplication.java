package com.videocall.server;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;

import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.util.ArrayList;
import java.util.Enumeration;
import java.util.List;

/**
 * Entry point của Backend Video Call Signaling Server (100% Java + Spring Boot).
 */
@SpringBootApplication
@org.springframework.scheduling.annotation.EnableScheduling
public class VideoCallServerApplication {

    private static final Logger log = LoggerFactory.getLogger(VideoCallServerApplication.class);

    @Value("${server.port:8080}")
    private int serverPort;

    public static void main(String[] args) {
        SpringApplication.run(VideoCallServerApplication.class, args);
    }

    /**
     * Sau khi server khởi động xong, in ra danh sách địa chỉ IP LAN để
     * người dùng nhập trực tiếp vào 2 điện thoại Android khi demo.
     */
    @EventListener(ApplicationReadyEvent.class)
    public void printConnectionInfo() {
        List<String> lanIps = findLanIpv4Addresses();
        log.info("==============================================================");
        log.info("  VIDEO CALL SIGNALING SERVER (JAVA) DA SAN SANG!");
        log.info("  Dashboard Web : http://localhost:{}", serverPort);
        log.info("  Emulator WS   : ws://10.0.2.2:{}/ws/signaling", serverPort);
        if (lanIps.isEmpty()) {
            log.info("  Chua tim thay IP LAN, hay kiem tra ket noi Wi-Fi.");
        } else {
            for (String ip : lanIps) {
                log.info("  Dien thoai LAN: {}:{}  (ws://{}:{}/ws/signaling)", ip, serverPort, ip, serverPort);
                log.info("  Dashboard LAN : http://{}:{}", ip, serverPort);
            }
        }
        log.info("==============================================================");
    }

    private List<String> findLanIpv4Addresses() {
        List<String> result = new ArrayList<>();
        try {
            Enumeration<NetworkInterface> interfaces = NetworkInterface.getNetworkInterfaces();
            while (interfaces.hasMoreElements()) {
                NetworkInterface nif = interfaces.nextElement();
                if (!nif.isUp() || nif.isLoopback() || nif.isVirtual()) {
                    continue;
                }
                Enumeration<InetAddress> addresses = nif.getInetAddresses();
                while (addresses.hasMoreElements()) {
                    InetAddress addr = addresses.nextElement();
                    if (addr instanceof Inet4Address && !addr.isLoopbackAddress()) {
                        result.add(addr.getHostAddress());
                    }
                }
            }
        } catch (Exception ex) {
            log.warn("Khong the doc danh sach card mang: {}", ex.getMessage());
        }
        return result;
    }
}
