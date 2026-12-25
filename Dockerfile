FROM node:22-alpine
WORKDIR /app
COPY server/*.mjs server/songs.json ./
RUN mkdir /data && chown node:node /data
USER node
ENV PORT=8080 PROFILE_FILE=/data/profiles.json
EXPOSE 8080
VOLUME ["/data"]
CMD ["node","api.mjs"]
