export type AuthValues = { name: string; email: string };
export type AuthState = { message: string; values?: AuthValues };

/** Check again on the server; HTML form validation can be bypassed. */
export function validateAuthInput(form: FormData, mode: "login" | "register") {
  const text = (field: string) => {
    const value = form.get(field);
    return typeof value === "string" ? value : "";
  };
  const values = {
    name: text("name").trim(),
    email: text("email").trim().toLowerCase(),
  };
  const password = text("password"); // Never trim or return a password to the UI.
  let message = "";
  if (mode === "register" && (values.name.length < 1 || values.name.length > 100)) {
    message = "Enter a name between 1 and 100 characters.";
  } else if (values.email.length > 320 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(values.email)) {
    message = "Enter a valid email address.";
  } else if (!password || (mode === "register" && password.length < 6)) {
    message = mode === "register" ? "Use a password with at least 6 characters." : "Enter your password.";
  } else if (mode === "register" && password !== text("confirmPassword")) {
    message = "Your passwords do not match.";
  }
  if (message) return { success: false as const, state: { message, values } };
  return { success: true as const, data: { ...values, password } };
}
