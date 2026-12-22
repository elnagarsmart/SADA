import type { Metadata } from "next";
import "./globals.css";
import PWA from "./pwa";
export const metadata: Metadata = { title: "SADA | صدى", description: "مساحتك الصوتية الخاصة", manifest: "/manifest.webmanifest", applicationName: "SADA", appleWebApp: { capable: true, title: "SADA", statusBarStyle: "black-translucent" } };
export default function RootLayout({children}:{children:React.ReactNode}) { return <html lang="ar" dir="rtl"><body><PWA />{children}</body></html>; }