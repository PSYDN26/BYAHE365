import { rollup } from './node_modules/rollup/dist/es/rollup.js';
import { readFileSync } from 'fs';

const code = readFileSync('./src/components/AddressPicker.tsx', 'utf8');
console.log('File length:', code.length, 'lines:', code.split('\n').length);
console.log('Last 50 chars:', JSON.stringify(code.slice(-50)));
