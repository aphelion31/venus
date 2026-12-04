import { useEffect } from "react";
import { useNavigate } from "react-router";
import { useAuth } from "~/lib/auth";

export default function IndexRoute() {
  const { user, loading } = useAuth();
  const navigate = useNavigate();

  useEffect(() => {
    if (loading) return;
    navigate(user ? "/dashboard" : "/login", { replace: true });
  }, [loading, user, navigate]);

  return null;
}
