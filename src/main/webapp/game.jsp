<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<!DOCTYPE html>
<html>
<head>
<title>오목 게임 (시간제한)</title>
<style>
    body { text-align: center; font-family: 'Malgun Gothic', sans-serif; background-color: #f0f0f0; }
    h2 { margin-bottom: 5px; }
    canvas { 
        background-color: #DCB35C; 
        cursor: pointer; 
        border: 2px solid #5A3A20; 
        box-shadow: 5px 5px 15px rgba(0,0,0,0.4); 
        border-radius: 5px;
    }
    #status { font-size: 24px; font-weight: bold; color: #333; margin: 10px 0; height: 30px; }
    #info { color: #666; font-size: 16px; margin-bottom: 10px; height: 20px;}
    /* 타이머 스타일 */
    #timer { 
        font-size: 40px; 
        font-weight: bold; 
        color: #e74c3c; 
        margin-bottom: 10px; 
        height: 50px;
    }
</style>
</head>
<body>
    <h2>웹소켓 오목 <span style="font-size:0.6em; color:gray;">(방: <span id="roomDisplay"></span>)</span></h2>
    
    <div id="timer"></div>
    
    <div id="status">연결 준비 중...</div>
    <div id="info">상대방을 기다리는 중입니다.</div>
    
    <canvas id="board" width="570" height="570"></canvas>

    <script>
        // 1. 방 번호와 시간 제한 입력 받기
        var roomId = prompt("입장할 방 번호를 입력하세요", "100");
        if (!roomId) roomId = "100";
        
        // 시간 제한은 방장(첫 입장)에게만 유효하지만 일단 다 물어봅니다.
        var timeLimit = prompt("시간 제한을 설정하세요 (초 단위)", "30");
        if (!timeLimit) timeLimit = "30";
        
        document.getElementById("roomDisplay").innerText = roomId;

        // 2. 캔버스 설정
        var canvas = document.getElementById("board");
        var ctx = canvas.getContext("2d");
        var gap = 30;

        function drawBoard() {
            ctx.clearRect(0, 0, canvas.width, canvas.height);
            ctx.beginPath();
            ctx.lineWidth = 1;
            for (var i = 0; i < 19; i++) {
                ctx.moveTo(gap/2, gap/2 + gap*i);
                ctx.lineTo(gap/2 + gap*18, gap/2 + gap*i);
                ctx.moveTo(gap/2 + gap*i, gap/2);
                ctx.lineTo(gap/2 + gap*i, gap/2 + gap*18);
            }
            ctx.stroke();
            
            // 화점
            [3, 9, 15].forEach(x => {
                [3, 9, 15].forEach(y => {
                    ctx.beginPath();
                    ctx.arc(gap/2 + gap*x, gap/2 + gap*y, 3, 0, 2*Math.PI);
                    ctx.fillStyle = "black";
                    ctx.fill();
                });
            });
        }
        drawBoard();

        // 3. 웹소켓 연결 (시간 파라미터 추가!)
        var host = window.location.host;
        // 주소 뒤에 ?time=30 을 붙여서 서버로 보냅니다.
        var ws = new WebSocket("ws://" + host + "/omok/omok/" + roomId + "?time=" + timeLimit);
        
        var myColor = ""; 
        var timerInterval;
        var timeLeft = 0;

        ws.onopen = function() {
            document.getElementById("status").innerText = "서버 접속 성공! 대기 중...";
            document.getElementById("status").style.color = "blue";
        };

        ws.onmessage = function(event) {
            var msg = event.data;
            var statusDiv = document.getElementById("status");
            var infoDiv = document.getElementById("info");
            var timerDiv = document.getElementById("timer");

            console.log("받은 메시지:", msg);

            if (msg.startsWith("INFO:")) {
                infoDiv.innerText = msg.substring(5);
            }
            else if (msg.startsWith("ERROR:")) {
                alert(msg.substring(6));
            }
            else if (msg.startsWith("START:")) {
                myColor = msg.split(":")[1]; 
                var kName = (myColor === "BLACK") ? "흑돌(⚫)" : "백돌(⚪)";
                statusDiv.innerText = "게임 시작! 당신은 " + kName + " 입니다.";
                statusDiv.style.color = (myColor === "BLACK") ? "black" : "#888";
            }
            else if (msg.startsWith("TIMER:")) {
                // ★ 타이머 리셋 신호 처리
                var serverTime = parseInt(msg.split(":")[1]);
                resetTimer(serverTime);
                
                // 안내 문구 갱신
                if (myColor === "BLACK") {
                     // 내가 흑이면, 타이머가 돌 때 내 차례인지 아닌지 알 수 있음 (서버가 정확하지만 클라는 추측)
                     // 여기서는 단순하게 타이머만 돌립니다.
                }
            }
            else if (msg.startsWith("PUT:")) {
                var parts = msg.split(":");
                var data = parts[1].split(",");
                var x = parseInt(data[0]);
                var y = parseInt(data[1]);
                var color = parseInt(data[2]); 
                drawStone(x, y, color);
            }
            else if (msg.startsWith("WIN:")) {
                // 승리/패배/시간초과/탈주 처리
                stopTimer();
                var content = msg.split(":")[1]; // "BLACK" or "WHITE (시간초과)" or "OPPONENT_LEFT"
                
                if (content === "OPPONENT_LEFT") {
                    alert("상대방이 나갔습니다. 기권승!");
                    statusDiv.innerText = "상대방 퇴장으로 승리!";
                } else {
                    var winnerColor = content.split(" ")[0]; // "BLACK"
                    var detail = "";
                    if(content.includes("시간초과")) detail = " (시간초과)";
                    
                    if (winnerColor === myColor) {
                        alert("승리했습니다!" + detail);
                        statusDiv.innerText = "🎉 승리! " + detail;
                    } else {
                        alert("패배했습니다..." + detail);
                        statusDiv.innerText = "😭 패배... " + detail;
                    }
                }
                ws.close();
            }
        };
        
        // ★ 타이머 함수
        function resetTimer(seconds) {
            stopTimer(); // 기존 타이머 정지
            timeLeft = seconds;
            document.getElementById("timer").innerText = timeLeft;
            
            timerInterval = setInterval(function() {
                timeLeft--;
                if (timeLeft >= 0) {
                    document.getElementById("timer").innerText = timeLeft;
                    if (timeLeft <= 5) {
                        document.getElementById("timer").style.color = "red";
                    } else {
                        document.getElementById("timer").style.color = "#e74c3c";
                    }
                } else {
                    stopTimer(); // 0초 되면 클라 타이머 멈춤 (판정은 서버가 함)
                }
            }, 1000);
        }

        function stopTimer() {
            if (timerInterval) clearInterval(timerInterval);
            document.getElementById("timer").innerText = "";
        }

        ws.onclose = function() {
            stopTimer();
            document.getElementById("status").innerText = "연결이 종료되었습니다.";
            document.getElementById("status").style.color = "red";
            canvas.onclick = null;
        };

        canvas.onclick = function(event) {
            if (myColor === "") return;
            var x = Math.round((event.offsetX - gap/2) / gap);
            var y = Math.round((event.offsetY - gap/2) / gap);
            if(x >= 0 && x < 19 && y >= 0 && y < 19) {
                ws.send(x + "," + y);
            }
        };

        function drawStone(x, y, color) {
            ctx.beginPath();
            var cx = gap/2 + x*gap;
            var cy = gap/2 + y*gap;
            ctx.arc(cx, cy, 13, 0, 2*Math.PI);
            var grd = ctx.createRadialGradient(cx-3, cy-3, 3, cx, cy, 13);
            if (color === 1) { 
                grd.addColorStop(0, "#555"); grd.addColorStop(1, "black");
            } else { 
                grd.addColorStop(0, "#fff"); grd.addColorStop(1, "#ddd");
            }
            ctx.fillStyle = grd;
            ctx.fill();
            if (color === 2) { ctx.strokeStyle = "#ccc"; ctx.stroke(); }
        }
    </script>
</body>
</html>