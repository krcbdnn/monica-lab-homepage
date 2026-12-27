package com.monicalab.common;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.core.io.Resource;
import org.springframework.core.io.support.PathMatchingResourcePatternResolver;

// 정적 CSS 주석 조기 종료 회귀 방지. CSS 주석은 처음 나오는 "*/"에서 닫히므로, 주석 본문에 "--color-*/--space-*"처럼
// "*" 바로 뒤 "/"를 쓰면 주석이 그 자리에서 끝나고 남은 텍스트와 다음 "*/"가 바로 뒤 규칙의 선택자 앞에 붙어 그 규칙
// 전체가 무효가 된다(home.css .notice-list, admin.css .alert에서 실제로 발생). 그 결과는 항상 "주석 밖에 남은 */"로
// 드러나므로, 모든 static CSS 파일에서 주석·문자열 밖의 "*/"가 0개인지 확인한다.
class StaticCssCommentTest {

    @Test
    void staticCssFilesHaveNoStrayCommentTerminator() throws IOException {
        Resource[] cssFiles = new PathMatchingResourcePatternResolver().getResources("classpath*:static/**/*.css");
        assertThat(cssFiles).as("static CSS files").isNotEmpty();

        List<String> violations = new ArrayList<>();
        for (Resource css : cssFiles) {
            String text;
            try (InputStream in = css.getInputStream()) {
                text = new String(in.readAllBytes(), StandardCharsets.UTF_8);
            }
            for (int line : strayCommentTerminatorLines(text)) {
                violations.add(css.getFilename() + ":" + line);
            }
        }

        assertThat(violations).as("주석/문자열 밖에 남은 '*/'(주석 조기 종료로 뒤 규칙이 무효가 됨)").isEmpty();
    }

    @Test
    void detectorFindsPrematurelyClosedComment() {
        String broken = "/* a\n   --x-*/--y-* b */\n.rule { color: red; }\n";
        String fixed = "/* a\n   --x-*, --y-* b */\n.rule { color: red; }\n";

        assertThat(strayCommentTerminatorLines(broken)).containsExactly(2);
        assertThat(strayCommentTerminatorLines(fixed)).isEmpty();
        assertThat(strayCommentTerminatorLines("a { content: \"*/\"; } /* ok */")).isEmpty();
    }

    private static List<Integer> strayCommentTerminatorLines(String css) {
        List<Integer> lines = new ArrayList<>();
        int line = 1;
        boolean inComment = false;
        char quote = 0;
        for (int i = 0; i < css.length(); i++) {
            char c = css.charAt(i);
            char next = i + 1 < css.length() ? css.charAt(i + 1) : 0;
            if (c == '\n') {
                line++;
            }
            if (inComment) {
                if (c == '*' && next == '/') {
                    inComment = false;
                    i++;
                }
            } else if (quote != 0) {
                if (c == '\\') {
                    i++;
                } else if (c == quote) {
                    quote = 0;
                }
            } else if (c == '/' && next == '*') {
                inComment = true;
                i++;
            } else if (c == '*' && next == '/') {
                lines.add(line);
                i++;
            } else if (c == '"' || c == '\'') {
                quote = c;
            }
        }
        return lines;
    }
}
