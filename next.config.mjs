/** @type {import('next').NextConfig} */
const nextConfig = {
  experimental: {
    serverActions: {
      bodySizeLimit: "2mb",
    },
  },
  async redirects() {
    return [
      {
        source: "/loans",
        destination: "/needs?category=financial_services",
        permanent: false,
      },
      {
        source: "/forex",
        destination: "/needs?category=forex_money_services",
        permanent: false,
      },
      {
        source: "/loans/:path*",
        destination: "/needs/:path*",
        permanent: false,
      },
      {
        source: "/forex/:path*",
        destination: "/needs/:path*",
        permanent: false,
      },
    ];
  },
};

export default nextConfig;
