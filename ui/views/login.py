import streamlit as st

import auth


def render():
    st.title("Airport Operations")
    st.subheader("Sign in")
    with st.form("login"):
        username = st.text_input("Username")
        password = st.text_input("Password", type="password")
        go = st.form_submit_button("Log in")
    if go:
        if auth.verify(username, password):
            auth.login(username)
            st.rerun()
        else:
            st.error("Wrong username or password.")
