import { defineConfig } from 'vite';
import plugin from '@vitejs/plugin-react';

// https://vitejs.dev/config/
export default defineConfig({
    plugins: [plugin()],
    server: {
        host: '127.0.0.1',
        port: 5173,
        strictPort: false,
        proxy: {
            '/api': {
                target: 'https://localhost:7232',
                changeOrigin: true,
                secure: false,
            }
        }
    }
})
