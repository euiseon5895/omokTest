package omok;

import javax.websocket.Session;
import java.util.Random;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

public class GameRoom {
    private Player p1, p2;
    private Player blackPlayer, whitePlayer;
    private Player currentPlayer; // 현재 턴인 사람
    
    private OmokRule rule;
    
    // ★ 타이머 관련 변수
    private int timeLimit; // 초 단위
    private ScheduledExecutorService scheduler = Executors.newScheduledThreadPool(1);
    private ScheduledFuture<?> timerTask; // 타이머 작업 핸들

    // 생성자에서 시간 제한을 받음
    public GameRoom(int timeLimit) {
        this.rule = new OmokRule();
        this.timeLimit = timeLimit;
    }
    
    public int getTimeLimit() { return timeLimit; }

    public synchronized void enterUser(Player player) {
        if (p1 == null) {
            p1 = player;
            p1.sendMessage("INFO:상대방을 기다리는 중... (제한시간: " + timeLimit + "초)");
        } else if (p2 == null) {
            p2 = player;
            startGame();
        } else {
            player.sendMessage("ERROR:방이 꽉 찼습니다.");
            try { player.getSession().close(); } catch(Exception e){}
        }
    }
    
    // 유저 퇴장 처리
    public synchronized void exitUser(Session session) {
        if (timerTask != null) timerTask.cancel(true); // 타이머 중지
        
        Player leaver = null;
        Player survivor = null;

        if (p1 != null && p1.getSession() == session) {
            leaver = p1; survivor = p2; p1 = null;
        } else if (p2 != null && p2.getSession() == session) {
            leaver = p2; survivor = p1; p2 = null;
        }

        if (survivor != null) {
            survivor.sendMessage("WIN:OPPONENT_LEFT"); // 기권승 처리
        }
    }

    private void startGame() {
        Random random = new Random();
        if (random.nextBoolean()) {
            blackPlayer = p1; whitePlayer = p2;
        } else {
            blackPlayer = p2; whitePlayer = p1;
        }
        
        blackPlayer.setStone(1);
        whitePlayer.setStone(2);

        blackPlayer.sendMessage("START:BLACK");
        whitePlayer.sendMessage("START:WHITE");
        
        // ★ 흑돌 타이머 시작!
        startTimer(blackPlayer);
    }
    
    // ★ 타이머 시작 메서드
    private void startTimer(Player turnPlayer) {
        currentPlayer = turnPlayer;
        
        // 기존 타이머 취소
        if (timerTask != null && !timerTask.isDone()) {
            timerTask.cancel(true);
        }
        
        // 클라이언트들에게 타이머 리셋 신호 전송
        broadcast("TIMER:" + timeLimit);

        // 시간 초과 시 실행될 작업 예약
        timerTask = scheduler.schedule(() -> {
            handleTimeOut(turnPlayer);
        }, timeLimit, TimeUnit.SECONDS);
    }
    
    // ★ 시간 초과 처리
    private void handleTimeOut(Player loser) {
        String winnerColor = (loser == blackPlayer) ? "WHITE" : "BLACK";
        broadcast("WIN:" + winnerColor + " (시간초과)");
        // 추가 게임 종료 로직이 있다면 여기에 작성
    }

    public void processMove(String msg, Session senderSession) {
        if (blackPlayer == null || whitePlayer == null) return;

        Player sender = (senderSession == blackPlayer.getSession()) ? blackPlayer : whitePlayer;
        
        // 내 턴이 아니면 무시
        if (sender != currentPlayer) return;

        try {
            String[] parts = msg.split(",");
            int x = Integer.parseInt(parts[0]);
            int y = Integer.parseInt(parts[1]);
            int myColor = sender.getStone();

            int result = rule.putStone(x, y, myColor);

            if (result == 0) {
                // 정상 착수
                broadcast("PUT:" + x + "," + y + "," + myColor);
                
                // ★ 턴 넘기기 & 타이머 재시작
                Player nextPlayer = (currentPlayer == blackPlayer) ? whitePlayer : blackPlayer;
                startTimer(nextPlayer);
                
            } else if (result == 100) {
                // 승리
                if (timerTask != null) timerTask.cancel(true); // 타이머 끔
                broadcast("PUT:" + x + "," + y + "," + myColor);
                broadcast("WIN:" + (myColor == 1 ? "BLACK" : "WHITE"));
            } else if (result == -2) {
                sender.sendMessage("INFO:이미 돌이 있습니다.");
            }

        } catch (Exception e) { e.printStackTrace(); }
    }

    private void broadcast(String msg) {
        if (p1 != null) p1.sendMessage(msg);
        if (p2 != null) p2.sendMessage(msg);
    }
}