const fs = require('fs');

function convertHtmlToJsx(htmlPath, jsxPath, componentName) {
    let html = fs.readFileSync(htmlPath, 'utf8');
    
    // Extract body content
    const bodyMatch = html.match(/<body>([\s\S]*?)<script/i);
    let bodyContent = bodyMatch ? bodyMatch[1] : html;
    
    // Basic JSX conversions
    bodyContent = bodyContent.replace(/class="/g, 'className="');
    bodyContent = bodyContent.replace(/for="/g, 'htmlFor="');
    
    // Close self-closing tags
    const voidElements = ['area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'param', 'source', 'track', 'wbr', 'circle', 'path', 'rect', 'line', 'polygon', 'polyline'];
    
    voidElements.forEach(tag => {
        const regex = new RegExp(`<${tag}([^>]*?)(?<!/)>`, 'gi');
        bodyContent = bodyContent.replace(regex, `<${tag}$1 />`);
    });
    
    // Fix inline styles (basic regex, won't catch everything perfectly but helps)
    bodyContent = bodyContent.replace(/style="([^"]*)"/g, (match, styles) => {
        const styleObj = {};
        styles.split(';').forEach(s => {
            if (!s.trim()) return;
            const [key, value] = s.split(':');
            if (key && value) {
                const camelKey = key.trim().replace(/-([a-z])/g, g => g[1].toUpperCase());
                styleObj[camelKey] = value.trim();
            }
        });
        return `style={${JSON.stringify(styleObj)}}`;
    });

    const jsx = `import React from 'react';\nimport { Link } from 'react-router-dom';\n\nconst ${componentName} = () => {\n  return (\n    <>\n${bodyContent}\n    </>\n  );\n};\n\nexport default ${componentName};\n`;
    
    fs.writeFileSync(jsxPath, jsx);
    console.log(`Converted ${htmlPath} to ${jsxPath}`);
}

convertHtmlToJsx('./website_html_backup/login.html', './website/src/pages/LoginPage.jsx', 'LoginPage');
convertHtmlToJsx('./website_html_backup/index.html', './website/src/pages/LandingPage.jsx', 'LandingPage');
