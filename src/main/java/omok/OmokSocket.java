package omok;

import javax.websocket.*;
import javax.websocket.server.PathParam;
import javax.websocket.server.ServerEndpoint;
import java.io.IOException;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

@ServerEndpoint("/omok/{roomId}")
public class OmokSocket {

    // 전체 방 목록
    private static Map<String, GameRoom> rooms = Collections.synchronizedMap(new HashMap<>());

    @OnOpen
    public void onOpen(Session session, @PathParam("roomId") String roomId) {
        // 1. URL 쿼리스트링에서 시간 제한 파라미터 읽기 (예: ?time=30)
        String queryString = session.getQueryString();
        int timeLimit = 30; // 기본값 30초
        
        if (queryString != null) {
            try {
                // "time=30" 같은 문자열 파싱
                for (String param : queryString.split("&")) {
                    String[] pair = param.split("=");
                    if (pair.length == 2 && pair[0].equals("time")) {
                        timeLimit = Integer.parseInt(pair[1]);
                    }
                }
            } catch (Exception e) {
                // 파싱 에러나면 기본값 유지
            }
        }

        // 2. 닉네임 및 Player 생성
        String tempName = "게스트_" + session.getId();
        Player newPlayer = new Player(session, tempName);
        
        // 3. 세션에 방 번호 저장 (필수!)
        session.getUserProperties().put("roomId", roomId);

        // 4. 방 입장 (방이 없으면 만들 때 timeLimit을 사용!)
        // 람다식에서 쓰기 위해 final 변수로 복사
        final int finalTime = timeLimit; 
        
        GameRoom room = rooms.computeIfAbsent(roomId, k -> new GameRoom(finalTime));
        room.enterUser(newPlayer); 
        
        System.out.println("입장: " + tempName + " (방: " + roomId + ", 시간: " + room.getTimeLimit() + "초)");
    }

    @OnMessage
    public void onMessage(String msg, Session session) {
        String roomId = (String) session.getUserProperties().get("roomId");
        if (roomId != null) {
            GameRoom room = rooms.get(roomId);
            if (room != null) {
                room.processMove(msg, session);
            }
        }
    }

    @OnClose
    public void onClose(Session session) {
        String roomId = (String) session.getUserProperties().get("roomId");
        if (roomId != null) {
            GameRoom room = rooms.get(roomId);
            if (room != null) {
                room.exitUser(session); // 퇴장 처리
                
                // (선택) 방에 아무도 없으면 방 삭제
                // if (room.isEmpty()) rooms.remove(roomId); 
            }
        }
        System.out.println("연결 종료");
    }
}